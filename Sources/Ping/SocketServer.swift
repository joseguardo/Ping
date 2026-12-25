import Foundation
import PingCore

/// Una llamada abierta de `ping-hook`, con un solo mensaje, o de una ventana de VS Code, que sigue abierta y manda varios.
/// Todo ocurre en la cola principal.
final class Call {
    private var fd: Int32, src: DispatchSourceRead?, buf = Data(), parsed = false, stream = false
    var onClose: (() -> Void)?
    init(fd: Int32, onMessage: @escaping (JSON, Call) -> Void) {
        self.fd = fd
        _ = fcntl(fd, F_SETFL, O_NONBLOCK)
        var on: Int32 = 1; setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, 4)
        let s = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main); src = s
        s.setCancelHandler { close(fd) }
        s.setEventHandler { [self] in   // el ciclo se rompe en finish()
            var c = [UInt8](repeating: 0, count: 65536)
            while true {
                let n = read(fd, &c, c.count)
                if n > 0 {
                    if parsed, !stream { continue }
                    // Solo se busca el final en lo recién llegado: releerlo todo bloquea Ping con mensajes grandes.
                    var a = 0
                    while !parsed || stream, let i = c[a..<n].firstIndex(of: 10) { buf.append(contentsOf: c[a..<i]); a = i + 1; deliver(onMessage); if src == nil { return } }
                    if parsed, !stream { continue }
                    buf.append(contentsOf: c[a..<n]); if buf.count > 32 << 20 { finish(); return }; continue
                }
                if n < 0 && (errno == EAGAIN || errno == EINTR) { break }
                let cb = onClose; finish(); cb?(); return
            }
        }
        s.resume()
    }
    private func deliver(_ f: (JSON, Call) -> Void) {
        parsed = true; let m = Wire.parse(buf); buf = Data()
        if let m { stream = stream || m["editor"] != nil; f(m, self) }
    }
    /// Envía un mensaje y deja la llamada abierta. Solo para las ventanas de VS Code.
    func send(_ o: JSON) -> Bool {
        guard src != nil, stream else { return false }
        var t = timeval(tv_sec: 2, tv_usec: 0); setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &t, socklen_t(MemoryLayout<timeval>.size))
        _ = fcntl(fd, F_SETFL, 0); defer { _ = fcntl(fd, F_SETFL, O_NONBLOCK) }
        return Wire.write(fd, Wire.line(o))
    }
    func reply(_ r: Reply) { guard src != nil else { return }
        // Bloqueante y con límite: una respuesta larga no cabe de una vez en el búfer del socket.
        var t = timeval(tv_sec: 2, tv_usec: 0); setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &t, socklen_t(MemoryLayout<timeval>.size))
        _ = fcntl(fd, F_SETFL, 0)
        Wire.write(fd, r.data); finish()
    }
    private func finish() { onClose = nil; src?.cancel(); src = nil }
}

final class SocketServer {
    /// false si ya hay otro Ping abierto o no se puede crear el socket.
    func start(_ onMessage: @escaping (JSON, Call) -> Void) -> Bool {
        if let fd = Wire.connect() { close(fd); return false }
        try? FileManager.default.createDirectory(atPath: Paths.home, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        unlink(Paths.socket)
        guard case (var a, let n)? = Wire.address() else { return false }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        let old = umask(0o177); defer { umask(old) }
        let ok = withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, n) } }
        guard ok == 0, listen(fd, 128) == 0 else { return false }
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
        // Un hilo propio con accept bloqueante: aunque la interfaz esté ocupada no se rechaza a nadie,
        // y no depende de que el sistema avise de cada conexión (con DispatchSource alguna se quedaba sin atender).
        let t = Thread {
            while true {
                let c = accept(fd, nil, nil)
                if c < 0 { if errno != EINTR && errno != ECONNABORTED { usleep(50_000) }; continue }
                _ = fcntl(c, F_SETFD, FD_CLOEXEC)
                DispatchQueue.main.async { _ = Call(fd: c, onMessage: onMessage) }
            }
        }
        t.name = "ping.accept"; t.qualityOfService = .userInitiated; t.start()
        return true
    }
}
