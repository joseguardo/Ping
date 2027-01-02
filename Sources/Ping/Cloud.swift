import Foundation
import PingCore

/// Todo lo que es propio de las sesiones en la nube de Anthropic. Por qué es así: spike/RESULTADOS.md.
/// El trabajo viaja en una rama de GitHub: la carpeta, el índice y HEAD del usuario no cambian.

/// Una sesión que sigue en la nube. Se guarda en disco: sobrevive a la sesión local y a Ping.
struct Away: Codable, Identifiable, Equatable {
    let id: String, title: String, cwd: String, tree: String, branch: String, repo: String, date: Date
    var note: String?
    var url: URL { URL(string: "https://claude.ai/code/" + id)! }
    private static let file = Paths.home + "/away.json"
    static func load() -> [Away] { FileManager.default.contents(atPath: file).flatMap { try? JSONDecoder().decode([Away].self, from: $0) }?.map { var a = $0; a.note = nil; return a } ?? [] }
    static func save(_ l: [Away]) {
        guard let d = try? JSONEncoder().encode(l) else { return }
        try? d.write(to: URL(fileURLWithPath: file), options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file)
    }
}

/// Lo que se va a enviar, para enseñarlo antes.
struct Cargo: Equatable {
    var root = "", head = "", repo = "", changed: [String] = [], untracked: [String] = [], ahead = 0
    var open: Bool?   // repo público; nil si no se ha podido saber
}

/// Pantalla de envío de una sesión.
struct Sending {
    enum Step: Equatable { case checking, ready, working(String), failed(String) }
    let id: String
    var step = Step.checking, cargo = Cargo(), picked = Set<String>()
    var busy: Bool { if case .working = step { true } else { false } }
}

struct Trouble: Error { let text: String; init(_ t: String) { text = t } }

enum Claude {
    /// El de las pruebas, el instalado o el que trae la extensión de VS Code más nueva. Nil si no hay ninguno.
    static var binary: String? {
        let env = ProcessInfo.processInfo.environment, fm = FileManager.default, ext = NSHomeDirectory() + "/.vscode/extensions"
        if env["PING_TEST"] == "1" { return env["PING_CLAUDE_BIN"] }
        let inExt = ((try? fm.contentsOfDirectory(atPath: ext)) ?? []).filter { $0.hasPrefix("anthropic.claude-code-") }
            .sorted { $0.compare($1, options: .numeric) == .orderedDescending }.map { "\(ext)/\($0)/resources/native-binary/claude" }
        return ([NSHomeDirectory() + "/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude"] + inExt).first(where: fm.isExecutableFile)
    }
}

enum Cloud {
    /// Ejecuta un programa y espera. Nunca en el hilo principal.
    static func run(_ bin: String, _ args: [String], in dir: String, input: String? = nil, env extra: [String: String] = [:], limit: Double = 120) -> (code: Int32, out: Data, err: String) {
        let p = Process(), o = Pipe(), e = Pipe(), i = Pipe()
        p.executableURL = URL(fileURLWithPath: bin); p.arguments = args; p.currentDirectoryURL = URL(fileURLWithPath: dir)
        p.environment = ProcessInfo.processInfo.environment.merging(["GIT_TERMINAL_PROMPT": "0", "GIT_OPTIONAL_LOCKS": "0"]) { $1 }.merging(extra) { $1 }
        p.standardOutput = o; p.standardError = e; p.standardInput = i
        do { try p.run() } catch { return (-1, Data(), error.localizedDescription) }
        let kill = DispatchWorkItem { p.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + limit, execute: kill)
        // Los dos canales a la vez: si uno se llena sin leerlo, el programa se queda parado.
        final class Box: @unchecked Sendable { var d = Data() }
        let box = Box(), g = DispatchGroup()
        DispatchQueue.global().async(group: g) { box.d = e.fileHandleForReading.readDataToEndOfFile() }
        if let input { try? i.fileHandleForWriting.write(contentsOf: Data(input.utf8)) }
        try? i.fileHandleForWriting.close()
        let out = o.fileHandleForReading.readDataToEndOfFile(); g.wait(); p.waitUntilExit(); kill.cancel()
        return (p.terminationStatus, out, String(decoding: box.d, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
    }
    @discardableResult static func git(_ a: [String], in dir: String, env: [String: String] = [:]) throws -> Data {
        let r = run("/usr/bin/git", a, in: dir, env: env)
        guard r.code == 0 else { throw Trouble(String(r.err.suffix(400))) }
        return r.out
    }
    static func line(_ a: [String], in dir: String, env: [String: String] = [:]) throws -> String {
        String(decoding: try git(a, in: dir, env: env), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// «dueño/repo» de una dirección de GitHub.
    static func repo(_ url: String) -> String? {
        guard let r = url.range(of: #"^(https://([^/@]+@)?github\.com/|(ssh://)?git@github\.com[:/])"#, options: .regularExpression) else { return nil }
        var s = String(url[r.upperBound...]); if s.hasSuffix("/") { s.removeLast() }; if s.hasSuffix(".git") { s.removeLast(4) }
        return s.range(of: #"^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$"#, options: .regularExpression) == nil ? nil : s
    }

    /// Mira qué se enviaría, sin cambiar ni enviar nada.
    static func check(_ dir: String) throws -> Cargo {
        var c = Cargo()
        guard let root = try? line(["rev-parse", "--show-toplevel"], in: dir), !root.isEmpty else { throw Trouble(T("Esta carpeta no es un repositorio de git")) }
        guard let head = try? line(["rev-parse", "--verify", "HEAD"], in: root) else { throw Trouble(T("El repositorio aún no tiene ningún commit")) }
        // Sin `remote get-url`: aplicaría los atajos del usuario y no se vería que es GitHub.
        guard let u = try? line(["config", "--get", "remote.origin.url"], in: root), let r = repo(u) else { throw Trouble(T("Hace falta que «origin» sea un repositorio de GitHub")) }
        c.root = root; c.head = head; c.repo = r
        for e in String(decoding: try git(["status", "--porcelain=v1", "-z", "-uall", "--no-renames"], in: root), as: UTF8.self).split(separator: "\0") where e.count > 3 {
            let f = String(e.dropFirst(3)); if e.hasPrefix("??") { c.untracked.append(f) } else { c.changed.append(f) }
        }
        c.ahead = Int((try? line(["rev-list", "--count", "HEAD", "--not", "--remotes=origin"], in: root)) ?? "") ?? 0
        c.open = visible(r)
        return c
    }
    /// ¿Lo puede ver cualquiera? Se pregunta a GitHub sin identificarse.
    private static func visible(_ repo: String) -> Bool? {
        if Lang.testing { return FileManager.default.fileExists(atPath: Paths.home + "/publico") }
        final class Box: @unchecked Sendable { var v: Bool? }
        let box = Box(), done = DispatchSemaphore(value: 0)
        var q = URLRequest(url: URL(string: "https://api.github.com/repos/" + repo)!, timeoutInterval: 6); q.httpMethod = "HEAD"
        URLSession.shared.dataTask(with: q) { _, r, _ in
            switch (r as? HTTPURLResponse)?.statusCode { case 200: box.v = true; case 404: box.v = false; default: break }
            done.signal()
        }.resume()
        _ = done.wait(timeout: .now() + 8); return box.v
    }

    static let ask = """
    Write a handoff so another Claude, which cannot see this conversation, can continue this work on another machine. Include: the goal, decisions made and why, options rejected and why, the current state of the work, next steps in order, and open questions. Use only what this conversation supports, and never include passwords, keys or tokens. Under 1500 words. Output only the handoff.
    """
    /// Claude resume la conversación en una copia que no se guarda: la original no cambia.
    static func handoff(_ id: String, in dir: String) throws -> String {
        guard let b = Claude.binary else { throw Trouble(T("No encuentro Claude en este Mac")) }
        // El texto va por la entrada: `--tools` se quedaría con el argumento siguiente.
        let r = run(b, ["-p", "--resume", id, "--fork-session", "--no-session-persistence", "--output-format", "json", "--tools", ""], in: dir, input: ask, limit: 240)
        guard r.code == 0, let j = Wire.parse(r.out), j["is_error"] as? Bool != true, let t = j["result"] as? String, !t.isEmpty else {
            throw Trouble(T("Claude no ha podido resumir la conversación") + (r.err.isEmpty ? "" : ": " + r.err.suffix(300)))
        }
        return String(t.prefix(18_000))   // probado hasta 20 KB
    }

    /// Guarda el trabajo en una rama nueva, la sube y abre un worktree en ella.
    static func ship(_ c: Cargo, picked: [String], branch: String) throws -> String {
        let fm = FileManager.default, tmp = fm.temporaryDirectory.path + "/ping-index-" + UUID().uuidString
        defer { try? fm.removeItem(atPath: tmp) }
        guard try line(["rev-parse", "HEAD"], in: c.root) == c.head else { throw Trouble(T("El repositorio ha cambiado mientras tanto: vuelve a intentarlo")) }
        let idx = try line(["rev-parse", "--path-format=absolute", "--git-path", "index"], in: c.root)
        if fm.fileExists(atPath: idx) { try fm.copyItem(atPath: idx, toPath: tmp) }
        let e = ["GIT_INDEX_FILE": tmp]
        try git(["add", "-u"], in: c.root, env: e)
        if !picked.isEmpty { try git(["--literal-pathspecs", "add", "--"] + picked, in: c.root, env: e) }
        let tree = try line(["write-tree"], in: c.root, env: e); var sha = c.head
        if try tree != line(["rev-parse", "HEAD^{tree}"], in: c.root) {
            // Lo que se sube es lo que se ha enseñado, ni un archivo más.
            let now = Set(String(decoding: try git(["diff-tree", "-r", "-z", "--name-only", "--no-renames", "HEAD", tree], in: c.root), as: UTF8.self).split(separator: "\0").map(String.init))
            guard now.isSubset(of: Set(c.changed + picked)) else { throw Trouble(T("El repositorio ha cambiado mientras tanto: vuelve a intentarlo")) }
            sha = try line(["commit-tree", tree, "-p", c.head, "-m", "Work in progress moved to the cloud by Ping"], in: c.root)
        }
        do { try git(["push", "-q", "origin", "\(sha):refs/heads/\(branch)"], in: c.root) }
        catch let t as Trouble { throw Trouble(T("GitHub no ha aceptado la rama: %@", t.text)) }
        return try worktree(c.root, branch, sha)
    }
    static func worktree(_ root: String, _ branch: String, _ sha: String?) throws -> String {
        let dir = Paths.home + "/cloud/" + (root as NSString).lastPathComponent + "-" + branch.replacingOccurrences(of: "ping/", with: "")
        try? FileManager.default.createDirectory(atPath: Paths.home + "/cloud", withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try git(["worktree", "add", "-q"] + (sha.map { ["-b", branch, dir, $0] } ?? [dir, branch]), in: root)
        try git(["config", "branch.\(branch).remote", "origin"], in: root); try git(["config", "branch.\(branch).merge", "refs/heads/" + branch], in: root)
        return dir
    }
    /// Trae lo que ha subido la nube. Si la carpeta ya no está, la vuelve a crear.
    static func fetch(_ a: Away) throws {
        if !FileManager.default.fileExists(atPath: a.tree) { try git(["worktree", "prune"], in: a.cwd); _ = try worktree(line(["rev-parse", "--show-toplevel"], in: a.cwd), a.branch, nil) }
        try git(["pull", "-q", "--ff-only"], in: a.tree)
    }

    static func branch(_ title: String) -> String {
        let plain = title.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
        let slug = plain.split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }.joined(separator: "-").prefix(32).trimmingCharacters(in: .init(charactersIn: "-"))
        return "ping/" + (slug.isEmpty ? "" : slug + "-") + String(UUID().uuidString.prefix(6)).lowercased()
    }
    static func prompt(_ handoff: String, _ c: Cargo, branch: String, stayed: [String], task: String) -> String {
        let left = stayed.isEmpty ? "" : "\nThese new files stayed on the Mac and are not in the branch: " + stayed.prefix(40).joined(separator: ", ") + (stayed.count > 40 ? " and \(stayed.count - 40) more" : "") + "."
        return """
        You are continuing work that was moved from a Claude Code session on the user's Mac. The user's computer may be off: they follow you from the Claude app on their phone.

        Repository: https://github.com/\(c.repo). The branch \(branch) on origin holds the user's work, including what was uncommitted on the Mac, whatever the handoff below says about that. Switch to \(branch) before anything else, and do all the work there.
        Commit and push to \(branch) after every meaningful step, because this machine can be reclaimed and unpushed work would be lost. Do not push to any other branch or open a pull request unless the user asks.\(left)

        \(task.isEmpty ? "Continue with the next steps in the handoff. If there are none, say you are ready and wait for the user." : "The user asks you to do this now:\n\(task)")

        Handoff from the Mac session:

        \(handoff)
        """
    }
    /// La sesión creada, en lo que escribe `claude --cloud`. La terminal puede haber partido la línea.
    static func created(_ screen: String) -> String? {
        let t = screen.filter { !$0.isWhitespace && $0 != "\0" }
        guard let r = t.range(of: #"claude\.ai/code/session_[A-Za-z0-9]+?(?=\?|Resume|$)"#, options: .regularExpression) else { return nil }
        return String(t[r].dropFirst("claude.ai/code/".count))
    }
}
