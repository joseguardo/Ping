import Foundation

/// Dónde está una carpeta dentro de git, leyendo solo sus ficheros (sin ejecutar git).
struct Place: Equatable {
    let main: String      // carpeta del repositorio principal
    let tree: String?     // nombre del worktree; nil en el principal
    let branch: String?
    var label: String { tree ?? T("principal") }

    init(main: String, tree: String?, branch: String?) { self.main = main; self.tree = tree; self.branch = branch }
    init?(_ dir: String) {
        guard dir.hasPrefix("/") else { return nil }
        func read(_ p: String) -> String? { (try? String(contentsOfFile: p, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) }
        // `standardizingPath` quitaría /private y la ruta ya no coincidiría con la de la sesión.
        func clean(_ p: String) -> String {
            var o: [Substring] = []
            for c in p.split(separator: "/") where c != "." { if c == ".." { _ = o.popLast() } else { o.append(c) } }
            return "/" + o.joined(separator: "/")
        }
        func path(_ p: String, from d: String) -> String { clean(p.hasPrefix("/") ? p : d + "/" + p) }
        var top = clean(dir), isDir: ObjCBool = false
        while !FileManager.default.fileExists(atPath: (top == "/" ? "" : top) + "/.git", isDirectory: &isDir) {
            if top == "/" { return nil }
            top = (top as NSString).deletingLastPathComponent
        }
        var git = top + "/.git", main = top, tree: String?
        if !isDir.boolValue {
            guard let l = read(git), l.hasPrefix("gitdir: ") else { return nil }
            git = path(String(l.dropFirst(8)), from: top)
            if let c = read(git + "/commondir") {   // solo lo tienen los worktrees, no los submódulos
                let common = path(c, from: git), n = (common as NSString).lastPathComponent
                main = n.hasPrefix(".") ? (common as NSString).deletingLastPathComponent : common
                tree = (top as NSString).lastPathComponent
            }
        }
        let head = read(git + "/HEAD")
        let ref = "ref: refs/heads/"
        self.init(main: main, tree: tree, branch: head.map { $0.hasPrefix(ref) ? String($0.dropFirst(ref.count)) : String($0.prefix(7)) })
    }
    /// Un worktree cuenta como su repositorio; el resto, como su propia carpeta.
    static func project(_ dir: String, _ p: Place?) -> String {
        if let p, p.tree != nil { return p.main }
        return dir.components(separatedBy: "/.claude/worktrees/")[0]
    }
    static func project(_ dir: String) -> String { project(dir, Place(dir)) }
}
