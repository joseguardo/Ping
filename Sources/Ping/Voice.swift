import AppKit

/// Dictado: escribe lo que dices en el campo que tengas delante. Nunca contesta un permiso.
@MainActor final class Voice: ObservableObject {
    enum State: Equatable { case idle, listening, finishing, sending(Int) }
    /// Un campo de texto en pantalla. `auto`: es el prompt de una sesión, lo único que puede enviarse solo.
    struct Field { let id: UUID, auto: Bool, read: () -> String, write: (String) -> Void, focus: () -> Void, send: () -> Void }

    @Published private(set) var state = State.idle
    @Published private(set) var note: String?
    @Published private(set) var target: UUID?
    weak var store: Store?
    var ear: Listener = Ear()
    private var fields: [Field] = [], base = "", wrote = "", said = "", turn = 0
    private var wanted: Date?   // se ha pedido dictar y el campo aún no está en pantalla
    private var down: Date?     // desde cuándo está pulsado el atajo que empezó el dictado
    private var spent = false   // este clic ya ha cancelado el envío
    static let hold = 0.4, limit = 300.0, tick = Jump.testing ? 0.25 : 1
    private static let words = ["Ping", "Claude", "Codex", "commit", "push", "pull request", "merge", "branch", "main", "rebase", "fix", "bug", "endpoint", "backend", "frontend", "API", "login", "token", "deploy", "staging", "build", "script", "test", "worktree", "prompt", "hook", "refactor", "TypeScript", "Python", "Swift", "JSON", "README"]

    var active: Bool { state != .idle }
    var onScreen: Bool { !fields.isEmpty }

    // MARK: campos

    func enter(_ f: Field) {
        fields.append(f); note = nil
        if let w = wanted { wanted = nil; if w.timeIntervalSinceNow > -1 { DispatchQueue.main.async { [weak self] in self?.begin() } } }
    }
    func leave(_ id: UUID) { fields.removeAll { $0.id == id }; if target == id { cancel() } }
    /// Si el texto no es el que ha puesto el dictado, lo ha tocado el usuario: manda él.
    func typed(_ id: UUID, _ t: String) { if target == id, active, t != wrote { cancel() } else if !active { note = nil } }

    // MARK: atajo, botón, Esc y clics

    func press() {
        switch state {
        case .listening: stop()
        case .sending: cancel()
        case .finishing: break
        case .idle: if wanted == nil || wanted!.timeIntervalSinceNow < -1 { down = Date(); go() }
        }
    }
    func release() {
        guard let d = down else { return }
        down = nil
        guard d.timeIntervalSinceNow <= -Self.hold else { return }
        wanted = nil; if state == .listening { stop() }
    }
    func tap() { if spent { spent = false; return }; press(); down = nil }
    func click() { spent = false; if case .sending = state { cancel(); spent = true } }
    /// Verdadero si Esc era para el dictado.
    func escape() -> Bool {
        switch state {
        case .idle: return false
        case .listening: stop(send: false)
        default: cancel()
        }
        return true
    }

    // MARK: dictar

    private func go() {
        guard let s = store, s.listen() else { return }
        if onScreen { begin() } else { wanted = Date() }
    }
    private func begin() {
        guard state == .idle, let s = store, let f = fields.last else { return }
        turn += 1; let id = turn
        note = nil; said = ""; wrote = f.read(); base = wrote; if let c = base.last, !c.isWhitespace { base += " " }
        if Jump.testing { Jump.log.append("teclado:voz") } else { s.panel?.makeKey() }
        f.focus(); target = f.id; state = .listening; caret()
        let auto = s.tongue == .auto, names = Set(s.sessions.values.flatMap { [$0.title, $0.repo] }).sorted().prefix(60)
        ear.start(auto ? s.spoken : s.tongue, both: auto, hints: Self.words + names, heard: { [weak self] t in
            if let self, id == turn, state == .listening { put(t) }
        }, failed: { [weak self] e in if let self, id == turn { fail(e) } })
        // Que no se quede el micrófono abierto por olvido.
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.limit) { [weak self] in if let self, id == turn, state == .listening { stop(send: false) } }
    }
    private func put(_ t: String) {
        guard !t.isEmpty, let f = fields.first(where: { $0.id == target }) else { return }
        said = t; wrote = base + t; f.write(wrote); caret()
    }
    /// Al enfocar un campo macOS selecciona todo: se deja el cursor al final para no borrarlo al escribir.
    private func caret() {
        DispatchQueue.main.async { [weak self] in DispatchQueue.main.async {
            if self?.active == true, let t = self?.store?.panel?.firstResponder as? NSTextView, t.isFieldEditor, !t.hasMarkedText() { t.setSelectedRange(NSRange(location: (t.string as NSString).length, length: 0)) }
        } }
    }
    private func stop(send: Bool = true) {
        state = .finishing; down = nil; let id = turn
        ear.stop { [weak self] t, l in
            guard let self, id == turn, state == .finishing else { return }
            put(t)
            if !said.isEmpty, store?.tongue == .auto { store?.spoken = l }
            if send, store?.autosend == true, !said.isEmpty, fields.first(where: { $0.id == self.target })?.auto == true { count(3, id) } else { cancel() }
        }
    }
    private func count(_ n: Int, _ id: Int) {
        guard id == turn else { return }
        if n == 0 { let f = fields.first { $0.id == target }; cancel(); f?.send(); return }
        state = .sending(n)
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.tick) { [weak self] in self?.count(n - 1, id) }
    }
    /// Para sin enviar y deja el texto como está.
    func cancel() {
        guard active else { return }
        turn += 1; ear.cancel(); state = .idle; target = nil; down = nil; wanted = nil
    }
    private func fail(_ e: EarError) {
        // Mientras macOS pregunta, `turn` no cambia: la respuesta llega aquí también.
        ear.cancel(); state = .idle; target = nil; down = nil
        switch e {
        case .silent: note = T("macOS te pide permiso para dictar")
        case .asked: note = T("Permiso concedido: ya puedes dictar")
        case .microphone: note = T("Activa Ping en Ajustes del Sistema › Privacidad y seguridad › Micrófono")
        case .speech: note = T("Activa Ping en Ajustes del Sistema › Privacidad y seguridad › Reconocimiento de voz")
        case .missing(let l): note = T("Falta el dictado en %@: descárgalo en Ajustes del Sistema › Teclado › Dictado", l == .es ? "Español" : "English")
        case .bare: note = T("Para dictar, abre Ping como app")
        case .failed: note = T("No se ha podido usar el micrófono")
        }
    }
    /// Solo para las capturas de diseño.
    func pose(_ st: State) { target = fields.last?.id; state = st }
}
