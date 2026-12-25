import Foundation

public typealias JSON = [String: Any]

public enum Agent: String { case claude, codex
    public var label: String { self == .claude ? "Claude" : "Codex" }
}

public enum Paths {
    static func env(_ k: String, _ d: String) -> String {
        ProcessInfo.processInfo.environment[k] ?? NSHomeDirectory() + d
    }
    public static let home = env("PING_HOME", "/.ping")
    public static let socket = home + "/ping.sock"
    public static let waiting = home + "/waiting"   // esperas de sesiones mientras Ping está cerrado
    public static let claude = env("PING_CLAUDE_DIR", "/.claude")
    public static let codex = env("PING_CODEX_DIR", "/.codex")
}

/// Lo que `ping-hook` tiene que imprimir y con qué código salir.
public struct Reply {
    public var stdout = "", stderr = "", code: Int32 = 0
    public init(stdout: String = "", stderr: String = "", code: Int32 = 0) {
        self.stdout = stdout; self.stderr = stderr; self.code = code
    }
    /// Sin decisión: el agente sigue con su flujo normal.
    public static let none = Reply()
    public var data: Data { Wire.line(["stdout": stdout, "stderr": stderr, "code": Int(code)]) }
    public init(_ d: JSON) {
        self.init(stdout: d["stdout"] as? String ?? "", stderr: d["stderr"] as? String ?? "", code: Int32(d["code"] as? Int ?? 0))
    }
}

public enum Wire {
    public static func parse(_ d: Data) -> JSON? { (try? JSONSerialization.jsonObject(with: d)) as? JSON }
    public static func text(_ o: Any, pretty: Bool = false) -> String {
        let opts: JSONSerialization.WritingOptions = pretty ? [.sortedKeys, .withoutEscapingSlashes, .prettyPrinted] : [.sortedKeys, .withoutEscapingSlashes]
        guard JSONSerialization.isValidJSONObject(o), let d = try? JSONSerialization.data(withJSONObject: o, options: opts) else { return "" }
        return String(decoding: d, as: UTF8.self)
    }
    public static func line(_ o: JSON) -> Data { Data((text(o) + "\n").utf8) }

    public static func address() -> (sockaddr_un, socklen_t)? {
        var a = sockaddr_un(); a.sun_family = sa_family_t(AF_UNIX)
        let path = Array(Paths.socket.utf8CString)
        guard path.count <= MemoryLayout.size(ofValue: a.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &a.sun_path) { p in path.withUnsafeBytes { p.copyMemory(from: $0) } }
        return (a, socklen_t(MemoryLayout<sockaddr_un>.size))
    }
    /// Descriptor conectado a Ping, o nil si la app no está abierta.
    public static func connect() -> Int32? {
        guard case (var a, let n)? = address() else { return nil }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0); guard fd >= 0 else { return nil }
        var on: Int32 = 1; setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, 4)
        // Si Ping está colgado, un aviso grande no puede frenar al agente.
        var t = timeval(tv_sec: 2, tv_usec: 0); setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &t, socklen_t(MemoryLayout<timeval>.size))
        let r = withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.connect(fd, $0, n) } }
        if r != 0 { close(fd); return nil }
        return fd
    }
    @discardableResult public static func write(_ fd: Int32, _ d: Data) -> Bool {
        let timed = fcntl(fd, F_GETFL) & O_NONBLOCK == 0
        return d.withUnsafeBytes { b in
            var o = 0
            while o < b.count {
                let n = Darwin.write(fd, b.baseAddress! + o, b.count - o)
                if n < 0 { if errno == EINTR { continue }; return false }
                o += n
                if o < b.count, timed { return false }   // escritura a medias en un socket bloqueante: venció el plazo
            }
            return true
        }
    }
}
