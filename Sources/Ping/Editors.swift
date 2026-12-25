import Foundation
import PingCore

/// Una ventana de VS Code con la extensión compañera de Ping (`vscode/`).
@MainActor final class Editor {
    let call: Call
    var folders: [String] = [], focused = false, claude = false
    init(_ c: Call) { call = c }
}

@MainActor final class Editors: ObservableObject {
    enum Answer { case ok, refused, lost }   // hecho, no se ha hecho, no se sabe
    private var all: [Editor] = []
    private var asked: [String: (editor: Editor, done: (Answer) -> Void)] = [:]
    /// Modo con el que VS Code abre las sesiones nuevas; nil si no se sabe.
    @Published private(set) var mode: String?
    /// ¿Está instalada la compañera? Entonces merece la pena esperar a que conecte una ventana recién abierta.
    var installed: Bool {
        if Jump.testing || !all.isEmpty { return !all.isEmpty }
        return ((try? FileManager.default.contentsOfDirectory(atPath: NSHomeDirectory() + "/.vscode/extensions")) ?? []).contains { $0.hasPrefix("local.ping-companion-") }
    }

    func receive(_ m: JSON, _ c: Call) {
        switch m["editor"] as? String {
        case "hello":
            let e = all.first { $0.call === c } ?? { let e = Editor(c); all.append(e); c.onClose = { [weak self, weak e] in if let e { self?.gone(e) } }; return e }()
            e.folders = m["folders"] as? [String] ?? []; e.focused = m["focused"] as? Bool ?? false; e.claude = m["claude"] as? Bool ?? false
            let s = m["mode"] as? String ?? "", n = s.isEmpty ? nil : s
            if mode != n { mode = n }
        case "ack":
            guard let id = m["id"] as? String, asked[id]?.editor.call === c else { return }
            answer(id, m["ok"] as? Bool == true ? .ok : .refused)
        default: break
        }
    }
    private func answer(_ id: String, _ a: Answer) { asked.removeValue(forKey: id)?.done(a) }
    private func gone(_ e: Editor) {
        all.removeAll { $0 === e }; if all.isEmpty { mode = nil }
        for (id, x) in asked where x.editor === e { answer(id, .lost) }
    }
    /// La ventana que tiene abierta esa carpeta, con Claude disponible.
    func window(_ cwd: String) -> Editor? {
        let c = Jump.real(cwd), l = all.filter { $0.claude && $0.folders.first.map(Jump.real) == c }
        return l.first(where: \.focused) ?? l.first
    }
    func order(_ e: Editor, _ o: JSON, _ done: @escaping @MainActor (Answer) -> Void) {
        let id = UUID().uuidString
        asked[id] = (e, done)
        guard e.call.send(o.merging(["id": id]) { a, _ in a }) else { return answer(id, .lost) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in self?.answer(id, .lost) }
    }
}
