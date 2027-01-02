import AppKit
import PingCore

enum St: Int { case wait, error, done, run, idle
    var word: String { [T("te espera"), T("error"), T("terminado"), T("trabajando"), T("en reposo")][rawValue] }
}

struct Session: Identifiable {
    let id: String, agent: Agent
    var name = "", cwd = "", st = St.idle, since = Date(), last: String?
    var pid: pid_t?, vscode = true, queued: [String] = [], notice: String?
    var home: Place?, place: Place?   // git en su carpeta de partida y donde trabaja ahora
    var dir = ""
    var auto = false     // Ping aprueba sus permisos; no se guarda: se apaga al cerrar la sesión o Ping
    var bypass = false   // el propio Claude corre en modo sin restricciones
    var free: Bool { auto || bypass }
    /// Relee git: la rama o la carpeta pueden haber cambiado.
    mutating func locate() { home = Place(cwd); place = dir.isEmpty || dir == cwd ? home : Place(dir) }
    var project: String { Place.project(cwd, home) }
    /// Worktree y rama: «principal · main». Nil fuera de git.
    var tree: String? {
        if let place { return place.label }
        let p = cwd.components(separatedBy: "/.claude/worktrees/"); return p.count > 1 ? p[1].components(separatedBy: "/")[0] : nil
    }
    var branch: String? { place?.branch }
    var repo: String { cwd.isEmpty ? "—" : (project as NSString).lastPathComponent }
    var title: String { name.isEmpty ? repo : name }
}

struct Project: Identifiable { let id: String, name: String, sessions: [Session]; var away: [Away] = [] }

/// Borde o esquina de la ventana: x -1 izquierda, 1 derecha; y -1 abajo, 1 arriba.
struct Grip: Equatable { var x = 0, y = 0 }

@MainActor final class Store: ObservableObject {
    enum Mode { case min, card, panel }
    @Published var sessions: [String: Session] = [:]
    @Published var requests: [Request] = []
    @Published var mode = Mode.min { didSet { if mode != .panel { Picker.shared.close() } else { quiet = false } } }
    @Published var selected: String? {
        didSet { if popped != nil, selected != popped { popped = nil; if selected == nil, mode == .panel { mode = .min } } }
    }
    /// Sesión cuyo hilo se ha abierto solo al terminar. Al cerrarlo se vuelve a la pastilla, no a la lista.
    var popped: String?
    /// Minimizado con el atajo: los permisos salen igual, pero las sesiones que terminan no abren su hilo.
    private(set) var quiet = false
    @Published var project: String?   // terminal abierta desde la cabecera de un proyecto
    @Published var creating: String? { didSet { note = nil; retry = nil } }  // carpeta de la sesión que se está creando
    @Published var sending: Sending?   // sesión que se está enviando a la nube
    @Published var away: [Away] = [] { didSet { if !demo { Away.save(away) } } }   // sesiones que siguen en la nube
    @Published var opening: String?   // carpeta que VS Code está abriendo para una sesión nueva
    @Published var note: String?      // aviso del formulario de sesión nueva
    var retry: (() -> Void)?
    var drafts: [UUID: String] = [:]  // planes a medio editar: sobreviven a minimizar la tarjeta
    @Published var answers: [UUID: Answers] = [:]   // preguntas a medio contestar: también sobreviven
    /// Lo escrito y adjuntado sin enviar en cada campo: sobrevive a minimizar.
    var unsent: [String: (text: String, files: [URL])] = [:]
    let terms = Terminals(), editors = Editors()
    /// Zona de lectura ampliada.
    @Published var big = UserDefaults.standard.bool(forKey: "big") { didSet { UserDefaults.standard.set(big, forKey: "big") } }
    /// Alto máximo del texto ampliado, dejando sitio en pantalla para lo demás.
    func tall(minus: CGFloat) -> CGFloat { max(240, min(720, (panel?.screen ?? NSScreen.main)?.visibleFrame.height ?? 800) - minus) }
    weak var panel: NSPanel?
    /// Tamaño elegido arrastrando un borde, uno por orientación. 0 en un eje: el automático.
    @Published private var tallSize = Store.stored("tallSize") { didSet { Self.save([tallSize.width, tallSize.height], "tallSize") } }
    @Published private var wideSize = Store.stored("wideSize") { didSet { Self.save([wideSize.width, wideSize.height], "wideSize") } }
    /// Escala de la pastilla.
    @Published var pill = Lang.testing ? 1 : min(max(UserDefaults.standard.object(forKey: "pill") as? Double ?? 1, pills.lowerBound), pills.upperBound) { didSet { Self.save(pill, "pill") } }
    static let pills = 0.8...2.5
    @Published var grip: Grip?   // borde bajo el puntero
    private static func stored(_ k: String) -> CGSize {
        guard !Lang.testing, let a = UserDefaults.standard.array(forKey: k) as? [Double], a.count == 2 else { return .zero }
        return .init(width: a[0], height: a[1])
    }
    var size: CGSize { get { vertical ? tallSize : wideSize } set { if vertical { tallSize = newValue } else { wideSize = newValue } } }
    var least: CGSize { vertical ? .init(width: 320, height: 220) : .init(width: 560, height: 140) }
    private var screen: CGSize { (panel?.screen ?? NSScreen.main)?.visibleFrame.size ?? .init(width: 1280, height: 800) }
    /// Ancho y alto elegidos, sin salirse de la pantalla actual. Nil: automático.
    var w: CGFloat? { size.width > 0 ? min(max(size.width, least.width), screen.width) : nil }
    var h: CGFloat? { size.height > 0 ? min(max(size.height, least.height), screen.height) : nil }
    /// La configuración, el formulario y la lista horizontal tienen el alto de su contenido.
    var stretches: Bool { mode == .card || mode == .panel && !settings && creating == nil && sending == nil && (vertical || selected != nil || project != nil) }
    var resized: Bool { mode == .min ? pill != 1 : size != .zero }
    func unsize() { if mode == .min { pill = 1 } else { size = .zero } }
    var demoFiles: [URL] = []
    @Published var vertical = UserDefaults.standard.bool(forKey: "vertical") { didSet { UserDefaults.standard.set(vertical, forKey: "vertical") } }
    @Published var settings = false { didSet { if !settings { Picker.shared.close() } } }   // pantalla de configuración
    @Published var lang = Lang.now { didSet { Lang.now = lang; Self.save(lang.rawValue, "lang") } }
    @Published var sound = Lang.testing ? true : UserDefaults.standard.object(forKey: "sound") as? Bool ?? true { didSet { Self.save(sound, "sound") } }
    /// Sonido de macOS, o `own` para el archivo del usuario.
    @Published var tone = (Lang.testing ? nil : UserDefaults.standard.string(forKey: "tone")) ?? "Tink" { didSet { Self.save(tone, "tone") } }
    @Published private(set) var file = Store.stored()
    /// Atajo que minimiza o abre Ping desde cualquier app. Nil: sin atajo, que se guarda como texto vacío.
    @Published var shortcut = Store.keys("shortcut", .standard) { didSet { Self.save(shortcut?.text ?? "", "shortcut") } }
    /// Atajo que empieza y para el dictado.
    @Published var dictate = Store.keys("dictate", .dictate) { didSet { Self.save(dictate?.text ?? "", "dictate") } }
    subscript(_ a: HotKey.Action) -> Shortcut? { get { a == .toggle ? shortcut : dictate } set { if a == .toggle { shortcut = newValue } else { dictate = newValue } } }
    private static func keys(_ name: String, _ standard: Shortcut) -> Shortcut? {
        guard !Lang.testing, let t = UserDefaults.standard.string(forKey: name) else { return standard }
        return t.isEmpty ? nil : Shortcut(t) ?? standard
    }
    let voice = Voice()
    @Published var tongue = (Lang.testing ? nil : UserDefaults.standard.string(forKey: "tongue").flatMap(Tongue.init)) ?? .auto { didSet { Self.save(tongue.rawValue, "tongue") } }
    /// Último idioma reconocido en automático: con él se enseña el texto mientras se habla.
    var spoken = (Lang.testing ? nil : UserDefaults.standard.string(forKey: "spoken").flatMap(Tongue.init)) ?? (Lang.now == .es ? .es : .en) { didSet { Self.save(spoken.rawValue, "spoken") } }
    /// Lo dictado a una sesión se envía solo tras una cuenta atrás.
    @Published var autosend = Lang.testing ? false : UserDefaults.standard.bool(forKey: "autosend") { didSet { Self.save(autosend, "autosend") } }
    init() { voice.store = self; if !CommandLine.arguments.contains(where: { $0 == "--demo" || $0 == "--shots" }) { away = Away.load() } }
    private(set) var playing: NSSound?
    static let own = "/", soundDir = Paths.home + "/sound"
    static let tones = ((try? FileManager.default.contentsOfDirectory(atPath: "/System/Library/Sounds")) ?? []).filter { $0.hasSuffix(".aiff") }.map { ($0 as NSString).deletingPathExtension }.sorted()
    /// Las pruebas no tocan las preferencias del usuario.
    private static func save(_ v: Any, _ k: String) { if !Lang.testing { UserDefaults.standard.set(v, forKey: k) } }
    private static func stored() -> URL? {
        ((try? FileManager.default.contentsOfDirectory(atPath: soundDir)) ?? []).filter { !$0.hasPrefix(".") }.sorted().first.map { URL(fileURLWithPath: soundDir + "/" + $0) }
    }
    /// El aviso. Un archivo del usuario suena 5 segundos como mucho.
    func chime() {
        playing?.stop()
        let mine = tone == Self.own ? file.flatMap { NSSound(contentsOf: $0, byReference: true) } : nil
        playing = mine ?? NSSound(named: tone) ?? NSSound(named: "Tink")
        playing?.play()
        if let mine { DispatchQueue.main.asyncAfter(deadline: .now() + 5) { mine.stop() } }
    }
    /// Elegir un sonido lo hace sonar; nil lo apaga.
    func choose(_ t: String?) {
        if let t { tone = t; sound = true; chime() } else { sound = false; playing?.stop() }
    }
    /// Guarda una copia del archivo y lo elige. Si no se puede reproducir o copiar, no cambia nada.
    func load(_ u: URL) -> Bool {
        let fm = FileManager.default, tmp = Self.soundDir + ".tmp"
        guard let n = NSSound(contentsOf: u, byReference: true), n.duration > 0 else { return false }
        do {
            try? fm.removeItem(atPath: tmp)
            try fm.createDirectory(atPath: tmp, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try fm.copyItem(atPath: u.path, toPath: tmp + "/" + u.lastPathComponent)
            if fm.fileExists(atPath: Self.soundDir) { try fm.removeItem(atPath: Self.soundDir) }
            try fm.moveItem(atPath: tmp, toPath: Self.soundDir)
        } catch { try? fm.removeItem(atPath: tmp); file = Self.stored(); return false }
        file = Self.stored(); choose(Self.own); return true
    }
    @Published var light = Lang.testing ? false : UserDefaults.standard.bool(forKey: "light") { didSet { Self.save(light, "light"); Picker.shared.close(); theme() } }
    @Published var darkPair = Theme.dark { didSet { Theme.dark = darkPair; Self.save(darkPair.text, Theme.key(light: false)); theme() } }
    @Published var lightPair = Theme.light { didSet { Theme.light = lightPair; Self.save(lightPair.text, Theme.key(light: true)); theme() } }
    /// Los dos colores del modo actual.
    var pair: Pair { get { light ? lightPair : darkPair } set { if light { lightPair = newValue } else { darkPair = newValue } } }
    func theme() { Theme.isLight = light; panel?.appearance = NSAppearance(named: light ? .aqua : .darkAqua); terms.repaint() }
    var demo = false
    private var calls: [UUID: Call] = [:]      // peticiones que esperan decisión
    private var waiters: [String: Call] = [:]  // como mucho una espera de prompt por sesión
    private var waitAt: [String: Date] = [:]   // de qué momento es cada espera
    private var asked: [UUID: Date] = [:]      // peticiones cuyo diálogo se ha visto abierto en Claude
    private var typed: [String: UUID] = [:]    // mensajes escritos en una terminal que Claude aún no ha confirmado

    var list: [Session] { sessions.values.sorted { ($0.st.rawValue, $1.since, $0.id) < ($1.st.rawValue, $0.since, $1.id) } }
    /// Por proyecto: primero los que tienen a alguien esperándote, luego por nombre. Dentro, por estado.
    var projects: [Project] {
        var g = Dictionary(grouping: list, by: \.project)
        for c in terms.all.keys where !sessions.values.contains(where: { $0.cwd == c }) { let p = Place.project(c); if g[p] == nil { g[p] = [] } }
        let far = Dictionary(grouping: away) { Place.project($0.cwd) }
        for p in far.keys where g[p] == nil { g[p] = [] }
        let names = Dictionary(grouping: g.keys) { ($0 as NSString).lastPathComponent }
        return g.map { p, l in
            let n = (p as NSString).lastPathComponent, up = ((p as NSString).deletingLastPathComponent as NSString).lastPathComponent
            return Project(id: p, name: p.isEmpty ? T("sin carpeta") : names[n]!.count > 1 ? "\(up)/\(n)" : n, sessions: l, away: far[p] ?? [])
        }.sorted {
            let a = $0.sessions.contains { $0.st == .wait }, b = $1.sessions.contains { $0.st == .wait }
            if a != b { return a }
            let c = $0.name.localizedStandardCompare($1.name); return c == .orderedSame ? $0.id < $1.id : c == .orderedAscending
        }
    }
    /// En la carpeta de sus sesiones si todas comparten una (p. ej. un worktree); si no, en la raíz del proyecto.
    func terminal(_ p: Project) {
        let dirs = Set(p.sessions.map(\.cwd))
        let c = dirs.count == 1 ? dirs.first! : terms.all[p.id] != nil ? p.id : terms.all.keys.sorted().first { k in Place.project(k) == p.id && !sessions.values.contains { $0.cwd == k } } ?? p.id
        terms.show(c); project = c
    }
    func count(_ s: St) -> Int { sessions.values.reduce(0) { $0 + ($1.st == s ? 1 : 0) } }

    // MARK: eventos de los hooks

    func receive(_ m: JSON, _ call: Call) {
        guard let agent = (m["agent"] as? String).flatMap(Agent.init), let e = m["event"] as? JSON,
              let id = e["session_id"] as? String, let name = e["hook_event_name"] as? String else { return call.reply(.none) }
        if name == "SessionEnd" { drop(id); return call.reply(.none) }
        let was = sessions[id]?.st
        var s = sessions[id] ?? Session(id: id, agent: agent)
        if let c = e["cwd"] as? String, s.cwd.isEmpty { s.cwd = c }
        if agent == .codex, s.name.isEmpty { s.name = codexName(id) ?? "" }
        let sub = e["agent_id"] != nil   // actividad de un subagente
        if !sub, let c = e["cwd"] as? String { s.dir = c }
        if !sub, let p = e["permission_mode"] as? String { s.bypass = p == "bypassPermissions" }
        s.locate()
        // Espera que se reconecta tras reiniciar Ping: solo vale si no ha pasado nada después.
        if let t = m["resume"] as? Double {
            let at = Date(timeIntervalSince1970: t)
            if s.st == .run || s.st == .wait || waiters[id] != nil && (waitAt[id] ?? .distantPast) >= at { return call.reply(.none) }
            s.last = e["last_assistant_message"] as? String ?? s.last
            if s.st == .idle, m["unseen"] as? Bool == true, name == "Stop" { s.st = .done }
            s.since = at; sessions[id] = s
            return wait(id, call, at)
        }
        switch name {
        case "UserPromptSubmit":
            if s.name.isEmpty, let p = e["prompt"] as? String, !p.hasPrefix("<") { s.name = String(p.split(separator: "\n").first?.prefix(48) ?? "") }
            clear(id); release(id); set(&s, .run); s.notice = nil; typed[id] = nil
            if popped == id, !busy { selected = nil }   // sigue en otro sitio
        case "PermissionRequest":
            let r = Request(agent: agent, session: id, event: e)
            if s.auto, r.automatic {   // sin sonido ni tarjeta
                if !requests.contains(where: { $0.session == id }) { set(&s, .run) }
                sessions[id] = s; return call.reply(r.allow())
            }
            set(&s, .wait); sessions[id] = s
            calls[r.id] = call; requests.append(r)
            call.onClose = { [weak self] in self?.gone(r.id) }
            if sound { chime() }
            // Un hilo que se abrió solo no debe tapar el permiso. Su sesión conserva el FIN.
            if popped != nil, !busy { selected = nil }
            if mode == .min { mode = .card }
            return
        case "PostToolUse", "PostToolUseFailure":
            if let r = requests.first(where: { $0.session == id && $0.matches(e) }) { finish(r.id, .none); settle(&s) }
            // Un aviso que llega con retraso, ya terminada la sesión, no la devuelve a «trabajando».
            let late = waiters[id] != nil && s.since.timeIntervalSinceNow > -3
            if !sub, !late, !pending(id) { set(&s, .run) }
        case "Stop":
            clear(id); s.last = e["last_assistant_message"] as? String ?? s.last
            if agent == .claude, !s.queued.isEmpty {
                let p = s.queued.removeFirst(); set(&s, .run)
                if let t = terminal(s) {   // la espera sigue: la suelta el propio mensaje al llegar
                    s.notice = nil; sessions[id] = s; wait(id, call)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.type(p, in: t, id) }
                    return
                }
                s.notice = Self.weak; sessions[id] = s
                return call.reply(Prompt.wake(p))
            }
            set(&s, pending(id) ? .wait : .done); sessions[id] = s
            if agent == .claude { wait(id, call) } else { call.reply(.none) }
            ended(id, was); return
        case "StopFailure", "Interrupt":
            clear(id); set(&s, name == "Interrupt" ? .idle : .error); stuck(&s)
            if let m = e["error_details"] as? String ?? e["error"] as? String { s.last = m }
        case "SessionStart":
            sessions[id] = s
            if agent == .claude, s.st != .run, s.st != .wait { return wait(id, call) }
        default: break
        }
        sessions[id] = s
        call.reply(.none)
        ended(id, was)
    }
    /// Si la sesión acaba de terminar y Ping está minimizado, abre su hilo. `reload`: no lo contó un hook, así que el mensaje se lee del disco.
    private func ended(_ id: String, _ was: St?, reload: Bool = false) {
        guard let s = sessions[id], s.st == .done, was != .done, mode == .min, !quiet, creating == nil, sending == nil, !settings else { return }
        if reload, s.agent == .claude, let l = Transcript.last(id) { sessions[id]?.last = l }
        popped = id; selected = id; mode = .panel
    }
    /// El usuario está escribiendo en Ping.
    private var busy: Bool { panel?.isKeyWindow == true }

    private func set(_ s: inout Session, _ st: St) { if s.st != st { s.st = st; s.since = Date() } }
    private func pending(_ id: String) -> Bool { requests.contains { $0.session == id } }
    /// Contestada una petición: si no quedan más, la sesión sigue trabajando, o ya había terminado (la pidió un subagente).
    private func settle(_ s: inout Session) { if !pending(s.id) { set(&s, waiters[s.id] == nil ? .run : .done) } }
    /// La sesión se paró sin terminar el turno: no hay por dónde entregar lo que estaba en cola.
    private func stuck(_ s: inout Session) { if !s.queued.isEmpty, waiters[s.id] == nil { s.notice = T("Sin enviar: escribe algo en la sesión y saldrá después") } }
    private func wait(_ id: String, _ c: Call, _ at: Date = Date()) {
        waiters[id]?.reply(.none); waiters[id] = c; waitAt[id] = at
        c.onClose = { [weak self, weak c] in if let c, self?.waiters[id] === c { self?.waiters[id] = nil } }
    }
    private func release(_ id: String) { waiters.removeValue(forKey: id)?.reply(.none) }
    /// Las de un subagente en segundo plano siguen vivas aunque la sesión principal avance; si se cancelan, su hook se cierra.
    private func clear(_ id: String, all: Bool = false) { for r in requests where r.session == id && (all || !r.sub) { finish(r.id, .none) } }
    private func drop(_ id: String) {
        clear(id, all: true); release(id); waitAt[id] = nil; typed[id] = nil; unsent[id] = nil
        if let c = sessions.removeValue(forKey: id)?.cwd, !sessions.values.contains(where: { $0.cwd == c }), project != c { terms.tidy(c) }
        if selected == id { selected = nil }
    }
    /// El agente cerró la llamada: la petición ya no existe.
    private func gone(_ rid: UUID) {
        guard let r = requests.first(where: { $0.id == rid }) else { return }
        finish(rid, .none)
        if var s = sessions[r.session], s.st == .wait { settle(&s); sessions[r.session] = s; ended(r.session, .wait) }
    }
    private func finish(_ rid: UUID, _ r: Reply) {
        calls.removeValue(forKey: rid)?.reply(r)
        requests.removeAll { $0.id == rid }; drafts[rid] = nil; answers[rid] = nil; asked[rid] = nil
        for k in unsent.keys where k.hasPrefix(rid.uuidString) { unsent[k] = nil }
        if mode == .card, requests.isEmpty { mode = .min }
    }

    // MARK: acciones del usuario

    func resolve(_ r: Request, _ reply: Reply) {
        finish(r.id, reply)
        if var s = sessions[r.session] { let was = s.st; settle(&s); sessions[r.session] = s; ended(r.session, was) }
    }
    /// Contesta la pregunta que se ve. Solo se envía cuando todas tienen respuesta.
    func answer(_ r: Request, _ text: String, picked: Bool) {
        let qs = r.questions; var a = answers[r.id] ?? Answers()
        guard qs.indices.contains(a.at) else { return }
        if picked { unsent[field(r, a.at)] = nil } else { a.picks[a.at] = nil }
        if a.answer(text, of: qs.count) { resolve(r, r.answer(Dictionary(a.given.map { (qs[$0.key].text, $0.value) }, uniquingKeysWith: { _, n in n }))) } else { answers[r.id] = a }
    }
    /// Pasa a otra pregunta sin contestar. Lo que se contestó escribiendo vuelve al campo.
    func move(_ r: Request, _ d: Int) {
        let qs = r.questions; var a = answers[r.id] ?? Answers()
        guard qs.indices.contains(a.at) else { return }
        // Lo que se cambió en una ya contestada vale al salir: se envía lo que se ve.
        if let p = a.picks[a.at] { a.change(p.isEmpty ? nil : qs[a.at].options.filter(p.contains).joined(separator: ", ")) }
        else if let g = a.given[a.at], !qs[a.at].options.contains(g), let t = unsent[field(r, a.at)]?.text, !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { a.change(t) }
        a.move(d, of: qs.count)
        let k = field(r, a.at)
        if let t = a.given[a.at], a.picks[a.at] == nil, !qs[a.at].options.contains(t), unsent[k] == nil { unsent[k] = (t, []) }
        answers[r.id] = a
    }
    func tick(_ r: Request, _ o: String) { var a = answers[r.id] ?? Answers(); a.picks[a.at, default: []].formSymmetricDifference([o]); answers[r.id] = a }
    /// Clave en `unsent` del campo de una pregunta.
    func field(_ r: Request, _ i: Int) -> String { r.id.uuidString + "\(i)" }
    /// Aprobar todo en una sesión: también lo que ya estaba esperando.
    func auto(_ id: String, _ on: Bool) {
        guard sessions[id] != nil else { return }
        sessions[id]?.auto = on
        if on { for r in requests where r.session == id && r.automatic { resolve(r, r.allow()) } }
    }
    /// Termina una sesión de Claude: se lo pide a su proceso y, si en 5 s no ha salido, lo fuerza. La conversación queda guardada.
    /// Codex no: un mismo proceso lleva varias sesiones.
    func stop(_ id: String) {
        guard let s = sessions[id], s.agent == .claude else { return }
        if demo { return drop(id) }
        guard let pid = s.pid, let t = Proc.owner(of: id, pid), kill(pid, SIGTERM) == 0 else { sessions[id]?.notice = T("No se ha podido terminar: hazlo en su ventana"); return }
        sessions[id]?.notice = T("Terminando…")
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            if Proc.start(pid) == t { kill(pid, SIGKILL) }
            self?.sync()
        }
    }
    /// «Ir allí»: Ping suelta la petición y el agente pregunta en su sitio.
    func answerThere(_ r: Request) { finish(r.id, .none); open(r.session) }
    func bump(_ id: String) -> Bool {
        guard let i = requests.firstIndex(where: { $0.session == id }) else { return false }
        requests.insert(requests.remove(at: i), at: 0); mode = .card; return true
    }
    func select(_ id: String) {
        if bump(id) { return }
        selected = id
        if sessions[id]?.last == nil, sessions[id]?.agent == .claude, !demo { sessions[id]?.last = Transcript.last(id) }
    }
    /// Enseña lo que espera respuesta o, si no hay nada, el panel como se dejó.
    func show() { quiet = false; mode = requests.isEmpty ? .panel : .card }
    /// El atajo. Al minimizar no se cierra nada ni se da nada por visto, a diferencia de `collapse`.
    func toggle() {
        if mode != .min { mode = .min; quiet = true; return }
        show()
        if mode == .panel, popped == nil, !settings, selected ?? creating ?? project != nil { panel?.makeKey() }   // hay dónde escribir
    }
    /// Deja en pantalla un campo donde dictar: el que ya haya, la sesión que estaba abierta o la última que cambió. Falso si no hay ninguna.
    /// Las que esperan un permiso no valen: se abriría su tarjeta. El permiso sigue pendiente.
    func listen() -> Bool {
        if voice.onScreen { popped = nil; return true }
        let free = sessions.values.filter { !pending($0.id) }
        guard let id = free.first(where: { $0.id == selected })?.id ?? free.max(by: { ($0.since, $0.id) < ($1.since, $1.id) })?.id else { show(); return false }
        popped = nil; settings = false; creating = nil; select(id); mode = .panel
        return true
    }
    func collapse() { back(); for (k, s) in sessions where s.st == .done || s.st == .error { sessions[k]?.st = .idle }; project = nil; creating = nil; settings = false; if sending?.busy != true { sending = nil }; mode = .min }
    func back() {
        if let id = selected, let st = sessions[id]?.st, st == .done || st == .error { sessions[id]?.st = .idle }
        selected = nil
    }
    /// Lo que entra por el hook, Claude lo recibe marcado como automático, no como escrito por el usuario.
    static var weak: String { T("Enviado como aviso automático: para aprobar algo, escríbelo en su terminal") }
    /// La terminal de Ping en la que corre la sesión, si la hay.
    private func terminal(_ s: Session) -> Term? { s.agent == .claude ? s.pid.flatMap(terms.owner) : nil }
    /// Escribe en la terminal de la sesión y comprueba que Claude lo recibe.
    private func type(_ t: String, in term: Term, _ id: String) {
        guard var s = sessions[id], let pid = s.pid else { return }
        // Con un permiso en pantalla, el Intro lo aprobaría.
        if pending(id) { s.queued.insert(t, at: 0); s.notice = T("En cola: se enviará al terminar"); sessions[id] = s; return }
        guard term.submit(t, to: pid) else {
            set(&s, .done); s.notice = T("Sin enviar: Claude no está listo en su terminal. «%@»", t); sessions[id] = s; return
        }
        let k = UUID(); typed[id] = k
        set(&s, .run); s.last = T("Tú: %@", t); s.notice = nil; sessions[id] = s
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            guard let self, typed[id] == k, var s = sessions[id] else { return }
            typed[id] = nil; s.notice = T("Escrito, pero Claude no lo ha confirmado: míralo en su terminal")
            if !pending(id) { set(&s, .done) }
            sessions[id] = s
        }
    }
    func send(_ text: String, to id: String, files: [URL] = []) {
        if !demo, sessions[id]?.agent == .claude, sessions[id]?.pid == nil { sync() }   // hay que saber dónde corre
        let t = Prompt.attach(text.trimmingCharacters(in: .whitespacesAndNewlines), files.map(\.path))
        guard !t.isEmpty, var s = sessions[id] else { return }
        func done(_ n: String?) { s.notice = n; sessions[id] = s; selected = nil }
        if demo { set(&s, .run); s.last = T("Tú: %@", t); return done(nil) }
        if s.agent == .codex {
            s.notice = T("Enviando a Codex…"); sessions[id] = s
            Codex.queue(id, t) { [weak self] ok in
                self?.sessions[id]?.notice = ok ? T("En cola en Codex") : T("Codex no aceptó el mensaje: «%@»", t)
                if ok, self?.selected == id { self?.selected = nil }
            }
        } else if let term = terminal(s), s.st != .run, s.st != .wait {
            type(t, in: term, id); if sessions[id]?.st == .run { selected = nil }
        } else if s.vscode, s.pid != nil {
            toCode(t, &s)
        } else if let w = waiters.removeValue(forKey: id) {
            w.reply(Prompt.wake(t)); set(&s, pending(id) ? .wait : .run); s.last = T("Tú: %@", t); done(Self.weak)
        } else if s.st == .run || s.st == .wait {
            s.queued.append(t); done(T("En cola: se enviará al terminar"))
        } else if s.vscode {
            toCode(t, &s)
        } else {
            s.notice = T("Esta sesión aún no está conectada a Ping. Escribe en ella una vez."); sessions[id] = s
        }
    }
    /// La extensión de Claude no admite recibir texto en una sesión ya abierta: se copia y lo pega la compañera de Ping o, si no puede, el usuario.
    private func toCode(_ t: String, _ s: inout Session) {
        let id = s.id, n = T("Copiado: pégalo en VS Code con ⌘V y pulsa Intro")
        Jump.copy(t); s.notice = n; sessions[id] = s
        Jump.vscode(s, editors, paste: t) { [weak self] in
            if self?.sessions[id]?.notice == n { self?.sessions[id]?.notice = T("Pegado en VS Code: pulsa Intro allí") }
        }
    }
    func open(_ id: String) {
        guard let s = sessions[id], !demo else { return }
        // Si corre en una terminal de Ping, «allí» es esa terminal.
        if let p = s.pid, let t = terms.owner(p) { terms.pick(t); terms.shown.insert(t.cwd); selected = nil; creating = nil; project = t.cwd; mode = .panel; return }
        Jump.to(s, editors)
    }
    /// El «+»: directo a VS Code, donde se escribe el prompt. Con ⌥, o sin VS Code, el formulario.
    func new(_ cwd: String, form: Bool) {
        settings = false
        if form || !Jump.installed { creating = cwd } else { start("", in: cwd, plan: false, asis: true) }
    }
    /// ¿Abre VS Code las sesiones en ese modo? No deja elegirlo desde fuera.
    func fits(plan: Bool, free: Bool) -> Bool {
        let m = editors.mode
        return Jump.installed && (plan ? m == "plan" : free ? m == "bypassPermissions" : m != "plan" && m != "bypassPermissions")
    }
    /// Sesión nueva de Claude en la extensión de VS Code, como las demás. Si allí no se abriría en el modo pedido,
    /// o no hay VS Code, se abre en una terminal de Ping. Con `asis` vale el modo que tenga VS Code.
    func start(_ text: String, in cwd: String, plan: Bool, free: Bool = false, asis: Bool = false, files: [URL] = []) {
        guard opening == nil else { return }
        var d: ObjCBool = false
        guard FileManager.default.fileExists(atPath: cwd, isDirectory: &d), d.boolValue else { creating = cwd; note = T("Esa carpeta no existe"); return }
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines), p = t.isEmpty && files.isEmpty ? "" : Prompt.attach(t, files.map(\.path))
        if asis || fits(plan: plan, free: free) {
            opening = cwd; note = nil; retry = nil
            return Jump.new(cwd, prompt: p.isEmpty ? nil : p, editors) { [weak self] r in
                guard let self else { return }
                opening = nil
                if r == .created { if creating == cwd { creating = nil }; return }
                creating = cwd
                // Sin «reintentar»: si el enlace sigue pendiente de aceptar, se crearían dos.
                if r == .unseen { note = T("No veo la sesión nueva en VS Code. Si te pide permiso para abrir el enlace, acéptalo allí."); return }
                note = T("VS Code no ha abierto Claude en esta carpeta. Si te pregunta si confías en ella, acepta y reintenta.")
                retry = { [weak self] in self?.start(text, in: cwd, plan: plan, free: free, asis: asis, files: files) }
            }
        }
        terms.add(cwd, claude: (plan || free || Jump.installed ? ["--permission-mode", plan ? "plan" : free ? "bypassPermissions" : "default"] : []) + (p.isEmpty ? [] : ["--", p]))
        terms.shown.insert(cwd); creating = nil; selected = nil; project = cwd
    }

    // MARK: la nube

    /// Enseña qué se enviaría. Aún no sale nada del Mac.
    func toCloud(_ id: String) {
        guard let s = sessions[id], s.agent == .claude, sending?.busy != true else { return }
        guard s.st != .run, s.st != .wait, !pending(id) else { sessions[id]?.notice = T("Espera a que termine para enviarla a la nube"); return }
        sending = Sending(id: id); sessions[id]?.notice = nil; popped = nil
        if demo { return }
        let dir = s.dir.isEmpty ? s.cwd : s.dir
        Task.detached {
            let r = Result { try Cloud.check(dir) }
            await MainActor.run { [self] in
                guard self.sending?.id == id, self.sending?.step == .checking else { return }
                switch r {
                case let .success(c): self.sending?.cargo = c; self.sending?.step = .ready
                case let .failure(e): self.sending?.step = .failed((e as? Trouble)?.text ?? "\(e)")
                }
            }
        }
    }
    func tick(_ file: String) { sending?.picked.formSymmetricDifference([file]) }
    /// El usuario ha visto la lista y acepta: resume, sube la rama y crea la sesión. Lo de la carpeta no se toca.
    func ship() {
        guard let m = sending, m.step == .ready, let s = sessions[m.id], !demo else { return }
        guard s.st != .run, s.st != .wait, !pending(m.id) else { sending?.step = .failed(T("Espera a que termine para enviarla a la nube")); return }
        let c = m.cargo, picked = c.untracked.filter(m.picked.contains), left = c.untracked.filter { !m.picked.contains($0) }, b = Cloud.branch(s.title)
        let task = (unsent["cloud" + m.id]?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines), cwd = s.cwd
        sending?.step = .working(T("Claude resume la conversación…"))
        Task.detached {
            do {
                let h = try Cloud.handoff(m.id, in: cwd)
                await MainActor.run { [self] in self.sending?.step = .working(T("Subiendo la rama a GitHub…")) }
                let tree = try Cloud.ship(c, picked: picked, branch: b), p = Cloud.prompt(h, c, branch: b, stayed: left, task: task)
                await MainActor.run { [self] in self.launch(p, Away(id: "", title: s.title, cwd: c.root, tree: tree, branch: b, repo: c.repo, date: Date()), from: m.id) }
            } catch { await MainActor.run { [self] in self.sending?.step = .failed((error as? Trouble)?.text ?? "\(error)") } }
        }
    }
    /// `claude --cloud` solo funciona en una terminal. Se ve mientras dura: si pregunta algo, contesta el usuario.
    private func launch(_ p: String, _ a: Away, from id: String) {
        sending = nil; unsent["cloud" + id] = nil; selected = nil; creating = nil; settings = false
        let t = terms.add(a.tree, claude: ["--cloud", p]); terms.shown.insert(a.tree); project = a.tree; mode = requests.isEmpty ? .panel : .card
        Task { @MainActor [weak self, weak t] in
            var quiet = 0
            while let t, let self, terms.all[a.tree]?.contains(where: { $0 === t }) == true {
                try? await Task.sleep(for: .milliseconds(300))
                if let new = Cloud.created(t.screen) {
                    away.append(Away(id: new, title: a.title, cwd: a.cwd, tree: a.tree, branch: a.branch, repo: a.repo, date: Date()))
                    sessions[id]?.notice = T("Sigue en la nube, en la rama %@", a.branch)
                    terms.remove(t); if project == a.tree { project = nil }
                    return
                }
                quiet = t.busy ? 0 : quiet + 1
                if quiet > 15 { break }   // Claude ha salido sin crearla: su terminal dice por qué
            }
            self?.sessions[id]?.notice = T("No se ha creado la sesión en la nube. Tu trabajo está a salvo aquí y en la rama %@", a.branch)
        }
    }
    /// Descarga la rama en su propia carpeta y abre allí la conversación.
    func bringBack(_ id: String) {
        guard let a = away.first(where: { $0.id == id }), !demo, a.note != T("Trayendo…") else { return }
        func note(_ n: String?) { if let i = away.firstIndex(where: { $0.id == id }) { away[i].note = n } }
        note(T("Trayendo…"))
        Task.detached {
            let r = Result { try Cloud.fetch(a) }
            await MainActor.run { [self] in
                if case let .failure(e) = r { return note(T("No se ha podido traer: %@", (e as? Trouble)?.text ?? "\(e)")) }
                note(nil); self.terms.add(a.tree, claude: ["--teleport", id]); self.terms.shown.insert(a.tree)
                self.selected = nil; self.creating = nil; self.settings = false; self.project = a.tree; if self.mode == .min { self.mode = .panel }
            }
        }
    }
    /// Solo la quita de la lista: ni la sesión, ni la rama, ni la carpeta se borran.
    func forget(_ id: String) { away.removeAll { $0.id == id } }

    // MARK: registro de sesiones de Claude (formato interno: si cambia, se ignora)

    func sync() {
        var seen = Set<String>()
        let dir = Paths.claude + "/sessions"
        for f in (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [] where f.hasSuffix(".json") {
            guard let d = FileManager.default.contents(atPath: dir + "/" + f), let j = Wire.parse(d), let id = j["sessionId"] as? String,
                  let pid = (j["pid"] as? Int).map(pid_t.init), kill(pid, 0) == 0, j["kind"] as? String ?? "interactive" == "interactive" else { continue }
            seen.insert(id)
            var s = sessions[id] ?? Session(id: id, agent: .claude)
            let isNew = sessions[id] == nil
            s.pid = pid; s.name = j["name"] as? String ?? s.name; s.cwd = j["cwd"] as? String ?? s.cwd
            s.vscode = (j["entrypoint"] as? String ?? "").contains("vscode")
            follow(j, &s, isNew)
            s.locate()
            let old = sessions[id]?.cwd, was = sessions[id]?.st
            if isNew || changed(sessions[id]!, s) { sessions[id] = s; ended(id, was, reload: true) }
            if let old, old != s.cwd, !sessions.values.contains(where: { $0.cwd == old }), project != old { terms.tidy(old) }
        }
        for (id, s) in sessions where s.agent == .claude {
            if let p = s.pid, !seen.contains(id), kill(p, 0) != 0 || replaced(p, id, seen) { drop(id) }
        }
        for (id, s) in sessions where s.agent == .codex { var n = s; n.locate(); if changed(s, n) { sessions[id] = n } }
        // Codex no avisa siempre al cerrar: se retiran las sesiones paradas hace 12 h.
        for (id, s) in sessions where s.agent == .codex && s.st != .run && s.st != .wait && s.since.timeIntervalSinceNow < -43200 { drop(id) }
    }
    /// Entre un `sync` y otro, solo el estado de las sesiones que trabajan o esperan: contestar en VS Code no avisa por ningún hook.
    func pulse() {
        guard sessions.values.contains(where: { $0.agent == .claude && ($0.st == .run || $0.st == .wait) }) else { return }
        let dir = Paths.claude + "/sessions"
        for f in (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [] where f.hasSuffix(".json") {
            guard let d = FileManager.default.contents(atPath: dir + "/" + f), let j = Wire.parse(d), let id = j["sessionId"] as? String,
                  var s = sessions[id], s.st == .run || s.st == .wait, let pid = s.pid, j["pid"] as? Int == Int(pid) else { continue }
            follow(j, &s, false)
            let was = sessions[id]?.st
            if changed(sessions[id]!, s) { sessions[id] = s; ended(id, was, reload: true) }
        }
    }
    /// Pone la sesión al día con el estado que Claude apunta en su registro.
    private func follow(_ j: JSON, _ s: inout Session, _ isNew: Bool) {
        let id = s.id, at = Date(timeIntervalSince1970: (j["statusUpdatedAt"] as? Double ?? 0) / 1000), st = j["status"] as? String
        // Entre un permiso y el siguiente el estado puede cambiar un instante: se espera a que se asiente.
        let calm = at.timeIntervalSinceNow < -0.4
        if st == "waiting" { for r in requests where r.session == id && asked[r.id] == nil { asked[r.id] = at } }
        else if calm, st != nil {
            // El diálogo estaba abierto y ya no: se ha contestado en Claude.
            let l = requests.filter { r in r.session == id && asked[r.id].map { at > $0 } ?? false }
            if !l.isEmpty {
                l.forEach { finish($0.id, .none) }
                if !pending(id) { s.since = at; if st == "idle" { s.st = .done; stuck(&s) } else { s.st = .run } }
            }
        }
        switch st {
        case "busy" where isNew || (at > s.since && s.st != .run && !pending(id)): s.st = .run; s.since = at
        case "waiting" where isNew || (calm && at > s.since && s.st != .wait && !pending(id)): s.st = .wait; s.since = at
        case "idle" where isNew: s.since = at
        case "idle" where (s.st == .run || s.st == .wait) && at.timeIntervalSince(s.since) > 1:
            clear(id)
            if !pending(id) { s.st = .done; s.since = at; stuck(&s) }   // terminó o se interrumpió sin avisar
        default: break
        }
    }
    private func replaced(_ p: pid_t, _ id: String, _ seen: Set<String>) -> Bool { sessions.values.contains { $0.pid == p && $0.id != id && seen.contains($0.id) } }
    private func changed(_ a: Session, _ b: Session) -> Bool { a.name != b.name || a.notice != b.notice || a.cwd != b.cwd || a.st != b.st || a.pid != b.pid || a.vscode != b.vscode || a.home != b.home || a.place != b.place }

    private func codexName(_ id: String) -> String? {
        guard let t = try? String(contentsOfFile: Paths.codex + "/session_index.jsonl", encoding: .utf8) else { return nil }
        return t.split(separator: "\n").last { $0.contains(id) }.flatMap { Wire.parse(Data($0.utf8))?["thread_name"] as? String }
    }
}

enum Proc {
    /// Cuándo arrancó un proceso, en segundos. Junto al pid lo identifica: macOS reutiliza los números.
    static func start(_ pid: pid_t) -> Double? {
        var i = proc_bsdinfo()
        guard pid > 1, proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &i, Int32(MemoryLayout<proc_bsdinfo>.size)) > 0 else { return nil }
        return Double(i.pbi_start_tvsec) + Double(i.pbi_start_tvusec) / 1e6
    }
    /// El arranque del proceso, solo si el registro de Claude confirma que es el de esa sesión. Ante la duda, nil.
    static func owner(of id: String, _ pid: pid_t) -> Double? {
        let dir = Paths.claude + "/sessions", f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "EEE MMM d HH:mm:ss yyyy"
        for n in (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [] where n.hasSuffix(".json") {
            guard let d = FileManager.default.contents(atPath: dir + "/" + n), let j = Wire.parse(d), j["sessionId"] as? String == id, j["pid"] as? Int == Int(pid),
                  let p = j["procStart"] as? String, let at = f.date(from: p.split(separator: " ").joined(separator: " ")), let t = start(pid) else { continue }
            return abs(at.timeIntervalSince1970 - t) < 2 ? t : nil
        }
        return nil
    }
}

enum Transcript {
    /// Último texto del asistente, leyendo solo el final del fichero.
    static func last(_ id: String) -> String? {
        let root = Paths.claude + "/projects"
        for d in (try? FileManager.default.contentsOfDirectory(atPath: root)) ?? [] {
            guard let h = FileHandle(forReadingAtPath: "\(root)/\(d)/\(id).jsonl") else { continue }
            let end = (try? h.seekToEnd()) ?? 0; try? h.seek(toOffset: end > 400_000 ? end - 400_000 : 0)
            for l in String(decoding: h.readDataToEndOfFile(), as: UTF8.self).split(separator: "\n").reversed() where l.contains("\"assistant\"") {
                guard let j = Wire.parse(Data(l.utf8)), j["type"] as? String == "assistant",
                      let c = (j["message"] as? JSON)?["content"] as? [JSON] else { continue }
                let t = c.compactMap { $0["type"] as? String == "text" ? $0["text"] as? String : nil }.joined(separator: "\n")
                if !t.isEmpty { return t }
            }
        }
        return nil
    }
}

enum Codex {
    static var binary: String? {
        let fm = FileManager.default, ext = NSHomeDirectory() + "/.vscode/extensions"
        let inExt = ((try? fm.contentsOfDirectory(atPath: ext)) ?? []).filter { $0.hasPrefix("openai.chatgpt-") }
            .sorted { $0.compare($1, options: .numeric) == .orderedDescending }.map { "\(ext)/\($0)/bin/macos-aarch64/codex" }
        return (inExt + ["/opt/homebrew/bin/codex", "/usr/local/bin/codex", NSHomeDirectory() + "/.local/bin/codex"]).first(where: fm.isExecutableFile)
    }
    static func queue(_ id: String, _ text: String, _ done: @escaping @MainActor (Bool) -> Void) {
        guard let b = binary else { Task { @MainActor in done(false) }; return }
        let p = Process(); p.executableURL = URL(fileURLWithPath: b)
        p.arguments = ["queue", "--thread=" + id, "--message=" + text]
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice; p.standardInput = FileHandle.nullDevice
        p.terminationHandler = { p in let ok = p.terminationStatus == 0; Task { @MainActor in done(ok) } }
        do { try p.run() } catch { Task { @MainActor in done(false) } }
    }
}

@MainActor enum Jump {
    static let code = "com.microsoft.VSCode"
    /// En las pruebas no se abre nada: se apunta aquí.
    static let testing = ProcessInfo.processInfo.environment["PING_TEST"] == "1"
    static var log: [String] = []
    static var installed: Bool { testing || NSWorkspace.shared.urlForApplication(withBundleIdentifier: code) != nil }
    static func folder(_ cwd: String, then: @escaping @MainActor () -> Void = {}) {
        if testing { log.append(cwd); return then() }
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: code), !cwd.isEmpty else { return then() }
        NSWorkspace.shared.open([URL(fileURLWithPath: cwd)], withApplicationAt: app, configuration: .init()) { _, _ in
            Task { @MainActor in try? await Task.sleep(for: .milliseconds(500)); then() }
        }
    }
    private static func claude(_ q: [URLQueryItem]) {
        var u = URLComponents(string: "vscode://anthropic.claude-code/open")!
        if !q.isEmpty { u.queryItems = q }
        if testing { log.append(u.string!) } else { NSWorkspace.shared.open(u.url!) }
    }
    static func real(_ p: String) -> String { URL(fileURLWithPath: p).resolvingSymlinksInPath().path }
    /// ¿Hay una ventana de VS Code con la extensión de Claude lista en esa carpeta? Cada una deja un fichero en ~/.claude/ide.
    static func ready(_ cwd: String) -> Bool {
        let dir = Paths.claude + "/ide"
        return ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).contains { f in
            guard f.hasSuffix(".lock"), let d = FileManager.default.contents(atPath: dir + "/" + f), let j = Wire.parse(d), j["ideName"] as? String == "Visual Studio Code",
                  let pid = (j["pid"] as? Int).map(pid_t.init), kill(pid, 0) == 0, let w = (j["workspaceFolders"] as? [String])?.first else { return false }
            return real(w) == real(cwd)
        }
    }
    enum New { case created, unseen, closed }   // creada, enlace enviado sin ver la sesión, ventana no disponible
    /// Sesiones de la extensión abiertas en esa carpeta.
    private static func sessions(_ cwd: String) -> Set<String> {
        let dir = Paths.claude + "/sessions", c = real(cwd)
        return Set(((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).compactMap { f in
            guard f.hasSuffix(".json"), let d = FileManager.default.contents(atPath: dir + "/" + f), let j = Wire.parse(d), (j["entrypoint"] as? String ?? "").contains("vscode"),
                  let w = j["cwd"] as? String, real(w) == c, let pid = (j["pid"] as? Int).map(pid_t.init), kill(pid, 0) == 0 else { return nil }
            return j["sessionId"] as? String
        })
    }
    /// Sesión nueva en la extensión. Si la ventana tiene la compañera de Ping, se lo pide a ella: sin diálogos.
    /// Si no, por un enlace. El enlace va a la ventana activa, así que antes se espera a que la de esa carpeta esté lista.
    /// Solo se da por hecha cuando aparece en el registro de Claude: VS Code puede estar pidiendo permiso para abrir el enlace.
    static func new(_ cwd: String, prompt: String?, _ eds: Editors, _ done: @escaping @MainActor (New) -> Void) {
        let watch: @MainActor (Set<String>) -> Void = { old in
            Task { @MainActor in
                for _ in 0..<(testing ? 10 : 100) { try? await Task.sleep(for: .milliseconds(300)); if !sessions(cwd).subtracting(old).isEmpty { return done(.created) } }
                done(.unseen)
            }
        }
        let link: @MainActor () -> Void = {
            let old = sessions(cwd)
            folder(cwd) {
                claude(prompt.map { [.init(name: "prompt", value: $0)] } ?? [])
                watch(old)
            }
        }
        let ask: @MainActor () -> Bool = {
            guard let w = eds.window(cwd) else { return false }
            let old = sessions(cwd)
            folder(cwd) {
                eds.order(w, ["do": "new", "prompt": prompt ?? ""]) { a in
                    switch a {
                    case .ok: done(.created)
                    case .refused: link()
                    case .lost: watch(old)   // puede que la haya abierto: con el enlace saldrían dos
                    }
                }
            }
            return true
        }
        if ask() { return }
        if ready(cwd) { return link() }
        folder(cwd) {
            Task { @MainActor in
                var late = eds.installed ? 10 : 0   // la compañera puede conectar algo después que Claude
                for _ in 0..<(testing ? 10 : 200) {
                    try? await Task.sleep(for: .milliseconds(300))
                    if ask() { return }
                    if ready(cwd) { if late == 0 { return link() }; late -= 1 }
                }
                if ready(cwd) { return link() }
                done(.closed)
            }
        }
    }
    /// Abre una sesión en VS Code y, si se pide, pega el texto que ya está copiado. `pasted` solo se llama si se ha pegado.
    static func vscode(_ s: Session, _ eds: Editors, paste: String? = nil, pasted: @escaping @MainActor () -> Void = {}) {
        let link: @MainActor () -> Void = { claude([.init(name: "session", value: s.id)]) }
        folder(s.cwd) {
            guard let w = eds.window(s.cwd) else { return link() }
            eds.order(w, paste.map { ["do": "paste", "session": s.id, "text": $0] } ?? ["do": "show", "session": s.id]) { a in
                if a == .ok { if paste != nil { pasted() } } else { link() }
            }
        }
    }
    static func copy(_ t: String) {
        if testing { return log.append("copia:" + t) }
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(t, forType: .string)
    }
    /// Enlaces de los mensajes: la web en el navegador, las rutas de ficheros en VS Code, y nada más.
    static func link(_ u: URL, cwd: String) {
        if ["http", "https"].contains(u.scheme?.lowercased() ?? "") { NSWorkspace.shared.open(u); return }
        guard u.scheme == nil || u.isFileURL, !u.path.isEmpty, let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: code) else { return }
        let f = u.path.hasPrefix("/") ? URL(fileURLWithPath: u.path) : URL(fileURLWithPath: cwd).appendingPathComponent(u.path)
        if FileManager.default.fileExists(atPath: f.path) { NSWorkspace.shared.open([f], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration()) }
    }
    static func to(_ s: Session, _ eds: Editors) {
        if s.agent == .codex { return folder(s.cwd) }
        if s.vscode { return vscode(s, eds) }
        // Terminal: activar la app que contiene el proceso.
        var p = s.pid ?? 0
        while p > 1 {
            if let a = NSRunningApplication(processIdentifier: p), a.activationPolicy == .regular { a.activate(); return }
            var i = proc_bsdinfo()
            guard proc_pidinfo(p, PROC_PIDTBSDINFO, 0, &i, Int32(MemoryLayout<proc_bsdinfo>.size)) > 0 else { return }
            p = pid_t(i.pbi_ppid)
        }
    }
}
