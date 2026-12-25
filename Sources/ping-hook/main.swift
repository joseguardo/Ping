// Lo ejecutan los hooks de Claude Code y Codex: `ping-hook claude|codex`.
// Regla: ante cualquier problema, salir con 0 y sin salida. Nunca romper al agente.
import Foundation
import PingCore

signal(SIGPIPE, SIG_IGN)
let parent = getppid(), born = Date().timeIntervalSince1970

/// `claude -p` y los programas hechos con el SDK no son sesiones con las que hablar: esperar los dejaría colgados.
/// La marca del entorno puede heredarse de otra sesión, así que también se miran los argumentos del agente.
func headless() -> Bool {
    if (ProcessInfo.processInfo.environment["CLAUDE_CODE_ENTRYPOINT"] ?? "").hasPrefix("sdk") { return true }
    var mib = [CTL_KERN, KERN_PROCARGS2, parent], n = 0
    guard sysctl(&mib, 3, nil, &n, nil, 0) == 0, n > 4 else { return false }
    var b = [UInt8](repeating: 0, count: n)
    guard sysctl(&mib, 3, &b, &n, nil, 0) == 0, n > 4 else { return false }
    let argc = Int(b.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) })   // después: ruta, relleno y argumentos
    var i = 4; while i < n, b[i] != 0 { i += 1 }; while i < n, b[i] == 0 { i += 1 }
    for a in b[i..<n].split(separator: 0, maxSplits: argc, omittingEmptySubsequences: false).prefix(argc).dropFirst() {
        let s = String(decoding: a, as: UTF8.self)
        if s == "--" { return false }   // lo demás es el prompt
        if s == "-p" || s == "--print" { return true }
    }
    return false
}

guard CommandLine.arguments.count > 1, let agent = Agent(rawValue: CommandLine.arguments[1]),
      let event = Wire.parse(FileHandle.standardInput.readDataToEndOfFile()),
      let name = event["hook_event_name"] as? String, agent == .codex || !headless() else { exit(0) }

// Esperan respuesta: permisos, y las sesiones de Claude inactivas (por si llega un prompt).
let idle = agent == .claude && ["Stop", "SessionStart"].contains(name)
// Con Ping cerrado, este fichero dice qué proceso guarda la espera de la sesión: solo el último.
let sid = event["session_id"] as? String ?? ""
let mark = sid.range(of: "^[A-Za-z0-9-]{1,80}$", options: .regularExpression) == nil ? nil : Paths.waiting + "/" + sid
let me = String(getpid())
func mine() -> Bool { mark.map { (try? String(contentsOfFile: $0, encoding: .utf8)) == me } ?? false }

var reached = false
/// Envía el mensaje y, si toca, espera la respuesta. Nil si Ping no está o se cerró sin contestar.
func ask(_ extra: JSON = [:]) -> Reply? {
    guard let fd = Wire.connect() else { return nil }
    defer { close(fd) }; reached = true
    guard Wire.write(fd, Wire.line(extra.merging(["agent": agent.rawValue, "event": event]) { a, _ in a })) else { return nil }
    guard name == "PermissionRequest" || idle else { return Reply.none }
    if mine() { unlink(mark!) }
    var buf = Data(), chunk = [UInt8](repeating: 0, count: 65536)
    while !buf.contains(10) {
        let n = read(fd, &chunk, chunk.count)
        if n < 0 && errno == EINTR { continue }
        if n <= 0 { return nil }
        buf.append(contentsOf: chunk[0..<n])
    }
    return Wire.parse(buf).map { Reply($0) }
}
func leave(_ r: Reply) -> Never {
    FileHandle.standardOutput.write(Data(r.stdout.utf8))
    FileHandle.standardError.write(Data(r.stderr.utf8))
    exit(r.code)
}

if let r = ask() { leave(r) }
let unseen = !reached   // Ping estaba cerrado cuando ocurrió
guard idle, let mark else {
    // La sesión ha avanzado con Ping cerrado: la espera anterior ya no vale.
    if agent == .claude, ["UserPromptSubmit", "SessionEnd"].contains(name), let mark { unlink(mark) }
    exit(0)
}
// Ping se ha cerrado: se espera a que vuelva, mientras viva el agente y nadie más nuevo tome el relevo.
try? FileManager.default.createDirectory(atPath: Paths.waiting, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
while true {
    guard (try? me.write(toFile: mark, atomically: true, encoding: .utf8)) != nil else { exit(0) }
    repeat {
        usleep(1_500_000)
        guard getppid() == parent else { if mine() { unlink(mark) }; exit(0) }
        guard mine(), FileManager.default.fileExists(atPath: CommandLine.arguments[0]) else { exit(0) }
    } while access(Paths.socket, F_OK) != 0
    if let r = ask(["resume": born, "unseen": unseen]) { leave(r) }
    guard mine() || access(mark, F_OK) != 0 else { exit(0) }
}
