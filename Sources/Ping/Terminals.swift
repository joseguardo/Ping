import SwiftUI
import SwiftTerm

/// Una terminal real: el shell del usuario en la carpeta del proyecto. Sigue viva aunque el panel se cierre.
@MainActor final class Term: NSObject, Identifiable, LocalProcessTerminalViewDelegate {
    let cwd: String, view = LocalProcessTerminalView(frame: .init(x: 0, y: 0, width: 540, height: 210))
    var onExit: (() -> Void)?
    /// Con `claude`, arranca Claude con esos argumentos y al salir deja un shell normal.
    init(cwd: String, claude: [String]? = nil) {
        self.cwd = cwd; super.init()
        view.processDelegate = self
        view.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        paint()
        let env = ProcessInfo.processInfo.environment; var sh = env["SHELL"] ?? "/bin/zsh"
        if claude != nil, !["zsh", "bash"].contains((sh as NSString).lastPathComponent) { sh = "/bin/zsh" }
        var e = Terminal.getEnvironmentVariables(termName: "xterm-256color") + ["TERM_PROGRAM=Ping", "SHELL=\(sh)"]
        for k in ["TMPDIR", "SSH_AUTH_SOCK"] { if let v = env[k] { e.append("\(k)=\(v)") } }
        var dir: ObjCBool = false
        let ok = FileManager.default.fileExists(atPath: cwd, isDirectory: &dir) && dir.boolValue
        if !ok { view.feed(text: "\u{1b}[33m\(T("La carpeta %@ no existe. Esta terminal está en tu carpeta personal.", cwd))\u{1b}[0m\r\n\r\n") }
        // El prompt va como argumento, nunca dentro del texto del comando: así no hay nada que escapar.
        // El `claude` del usuario si lo tiene en su shell; si no, el que encuentre Ping.
        let bin = Claude.binary ?? "claude", find = env["PING_TEST"] == "1" ? "" : "command -v claude >/dev/null && b=claude; "
        let args = claude.map { ["-i", "-c", "b=$1; shift; \(find)\"$b\" \"$@\"; exec \(sh) -l", "ping", bin] + $0 } ?? []
        view.startProcess(executable: sh, args: args, environment: e, execName: "-" + (sh as NSString).lastPathComponent, currentDirectory: ok ? cwd : NSHomeDirectory())
    }
    /// Colores de la terminal según el modo y los dos colores elegidos.
    func paint() {
        let light = Theme.isLight
        let s = Theme.shades(light ? Theme.light : Theme.dark, light: light), p = Theme.ansi(light: light)
        func c(_ t: Tone) -> NSColor { NSColor(SwiftUI.Color(s[t.rawValue])) }
        view.nativeBackgroundColor = c(.bg); view.nativeForegroundColor = c(.fg); view.caretColor = c(.accent)
        view.installColors(p.map { SwiftTerm.Color(red: UInt16($0 >> 16 & 255) * 257, green: UInt16($0 >> 8 & 255) * 257, blue: UInt16($0 & 255) * 257) })
        view.needsDisplay = true
    }
    /// Lo que se ve en la terminal.
    var screen: String { String(decoding: view.getTerminal().getBufferAsData(), as: UTF8.self) }
    /// ¿Hay algo ejecutándose dentro del shell?
    var busy: Bool {
        let p = view.process.shellPid; var kids = [pid_t](repeating: 0, count: 64)
        return p > 0 && proc_listchildpids(p, &kids, Int32(kids.count * MemoryLayout<pid_t>.size)) > 0
    }
    /// ¿Está este proceso en primer plano y listo para recibir texto? Si no, lo escrito acabaría en el shell.
    func takes(_ pid: pid_t) -> Bool {
        var i = proc_bsdinfo()
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &i, Int32(MemoryLayout<proc_bsdinfo>.size)) > 0 else { return false }
        return i.e_tpgid == i.pbi_pgid && view.getTerminal().bracketedPasteMode
    }
    /// Escribe un mensaje como lo haría el usuario: pegado de una vez y, aparte, Intro.
    func submit(_ text: String, to pid: pid_t) -> Bool {
        guard takes(pid) else { return false }
        // Sin caracteres de control: podrían cerrar el pegado antes de tiempo o actuar como teclas.
        let t = String(String.UnicodeScalarView(text.replacingOccurrences(of: "\r\n", with: "\n").unicodeScalars.filter { $0 == "\n" || $0 == "\t" || $0.properties.generalCategory != .control }))
        view.send(EscapeSequences.bracketedPasteStart + Array(t.utf8) + EscapeSequences.bracketedPasteEnd)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in if let self, takes(pid) { view.send([13]) } }
        return true
    }
    func close() {
        onExit = nil; let p = view.process.shellPid
        if p > 0 { kill(p, SIGHUP) }
        view.terminate(); view.removeFromSuperview()
        // Recoge el proceso para no dejar restos; si ignora el aviso, se fuerza.
        if p > 0 { DispatchQueue.global().async {
            var st: Int32 = 0
            for _ in 0..<20 { if waitpid(p, &st, WNOHANG) != 0 { return }; usleep(100_000) }
            kill(p, SIGKILL); waitpid(p, &st, 0)
        } }
    }
    nonisolated func processTerminated(source: TerminalView, exitCode: Int32?) { DispatchQueue.main.async { MainActor.assumeIsolated { self.onExit?() } } }
    nonisolated func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}
    nonisolated func setTerminalTitle(source: LocalProcessTerminalView, title: String) {}
    nonisolated func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
}

@MainActor final class Terminals: ObservableObject {
    @Published private(set) var all: [String: [Term]] = [:]
    @Published var current: [String: ObjectIdentifier] = [:]
    @Published var shown = Set<String>()
    var focus: Term?   // la próxima terminal que debe tomar el teclado al aparecer

    func active(_ cwd: String) -> Term? { let l = all[cwd] ?? []; return l.first { $0.id == current[cwd] } ?? l.last }
    func show(_ cwd: String) { if active(cwd) == nil { add(cwd) } else { focus = active(cwd) }; shown.insert(cwd) }
    @discardableResult func add(_ cwd: String, claude: [String]? = nil) -> Term {
        let t = Term(cwd: cwd, claude: claude); t.onExit = { [weak self, weak t] in if let t { self?.remove(t) } }
        focus = t; current[cwd] = t.id; all[cwd, default: []].append(t); return t
    }
    /// La terminal de Ping dentro de la que corre un proceso, si la hay.
    func owner(_ pid: pid_t) -> Term? {
        let by = Dictionary(all.values.joined().map { ($0.view.process.shellPid, $0) }, uniquingKeysWith: { a, _ in a })
        var p = pid
        while p > 1 {
            if let t = by[p] { return t }
            var i = proc_bsdinfo()
            guard proc_pidinfo(p, PROC_PIDTBSDINFO, 0, &i, Int32(MemoryLayout<proc_bsdinfo>.size)) > 0 else { return nil }
            p = pid_t(i.pbi_ppid)
        }
        return nil
    }
    func repaint() { all.values.joined().forEach { $0.paint() } }
    func pick(_ t: Term) { focus = t; current[t.cwd] = t.id }
    func remove(_ t: Term) {
        t.close(); all[t.cwd]?.removeAll { $0 === t }
        if all[t.cwd]?.isEmpty ?? true { all[t.cwd] = nil; shown.remove(t.cwd) }
    }
    /// Cerrar a mano: si hay algo en marcha, pregunta antes.
    func ask(_ t: Term) { if !t.busy || Self.confirm(T("Hay un comando en marcha en esta terminal."), T("Cerrar terminal")) { remove(t) } }
    /// Al irse la última sesión de una carpeta se retiran sus terminales, salvo las que estén ejecutando algo.
    func tidy(_ cwd: String) { for t in all[cwd] ?? [] where !t.busy { remove(t) } }
    func quit() {
        let n = all.values.joined().filter(\.busy).count
        if n == 0 || Self.confirm(n == 1 ? T("Hay 1 terminal ejecutando algo. Al salir se interrumpe.") : T("Hay %@ terminales ejecutando algo. Al salir se interrumpe.", n), T("Salir de Ping")) { NSApp.terminate(nil) }
    }
    static func confirm(_ t: String, _ ok: String) -> Bool {
        let a = NSAlert(); a.messageText = t; a.addButton(withTitle: ok); a.addButton(withTitle: T("Cancelar"))
        a.window.level = .popUpMenu; NSApp.activate()
        return a.runModal() == .alertFirstButtonReturn
    }
}

struct TermHost: NSViewRepresentable {
    let t: Term, all: Terminals
    final class Box: NSView {
        var then: (() -> Void)?
        override func viewDidChangeEffectiveAppearance() {
            super.viewDidChangeEffectiveAppearance()
            effectiveAppearance.performAsCurrentDrawingAppearance { layer?.backgroundColor = NSColor(SwiftUI.Color.bg).cgColor }
        }
        // SwiftUI inserta la vista con tamaño cero; pasárselo a la terminal le haría perder el texto.
        override func layout() { super.layout(); if bounds.width > 40, bounds.height > 40 { for v in subviews where v.frame != bounds { v.frame = bounds; v.needsDisplay = true } } }
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); if window != nil { then?() } }
    }
    func makeNSView(context: Context) -> Box {
        let b = Box(); let v = t.view
        b.wantsLayer = true; b.viewDidChangeEffectiveAppearance()
        v.removeFromSuperview(); v.autoresizingMask = []; b.addSubview(v)
        b.then = { [weak b] in
            guard all.focus === t else { return }
            all.focus = nil
            DispatchQueue.main.async { b?.window?.makeKey(); b?.window?.makeFirstResponder(v) }
        }
        return b
    }
    func updateNSView(_ v: Box, context: Context) {}
}

/// Franja con pestañas y la terminal activa de una carpeta.
struct TermPane: View {
    @ObservedObject var s: Store; @ObservedObject var ts: Terminals; let cwd: String, width: CGFloat, height: CGFloat
    init(_ s: Store, _ cwd: String, width: CGFloat, height: CGFloat? = nil) { self.height = height ?? 224; self.s = s; ts = s.terms; self.cwd = cwd; self.width = width }
    var body: some View {
        if ts.shown.contains(cwd), let t = ts.active(cwd) {
            VStack(spacing: 0) {
                HLine()
                HStack(spacing: 0) {
                    Text(">_").font(mono(11)).foregroundStyle(SwiftUI.Color.accent).padding(.horizontal, 12)
                    ForEach(Array((ts.all[cwd] ?? []).enumerated()), id: \.element.id) { i, x in
                        Hover { ts.pick(x) } c: { Text("\(i + 1)").foregroundStyle(x === t ? SwiftUI.Color.strong : .dim).frame(width: 26, height: 25).overlay(alignment: .bottom) { if x === t { SwiftUI.Color.accent.frame(height: 1) } } }
                    }
                    Hover { ts.add(cwd) } c: { Text("+").foregroundStyle(SwiftUI.Color.dim).frame(width: 26, height: 25) }.help(T("Otra terminal"))
                    Text((cwd as NSString).abbreviatingWithTildeInPath).foregroundStyle(SwiftUI.Color.dim).lineLimit(1).truncationMode(.head).padding(.horizontal, 10).help(cwd)
                    Spacer(minLength: 0)
                    Hover { ts.shown.remove(cwd); if s.project != nil { s.project = nil } } c: { Text(T("ocultar")).foregroundStyle(SwiftUI.Color.dim).padding(.horizontal, 6).frame(height: 25) }.help(T("Sigue abierta por detrás"))
                    Hover { ts.ask(t); if ts.all[cwd] == nil { s.project = nil } } c: { Text(T("cerrar")).foregroundStyle(SwiftUI.Color.dim).padding(.horizontal, 6).frame(height: 25) }.help(T("Termina esta terminal")).padding(.trailing, 6)
                }
                HLine()
                TermHost(t: t, all: ts).id(t.id).padding(.leading, 8).padding(.vertical, 4).frame(width: width, height: height)
            }.font(ui(12)).frame(width: width)
        }
    }
}
struct TermButton: View {
    @ObservedObject var ts: Terminals; let cwd: String
    var body: some View {
        if !ts.shown.contains(cwd) {
            HLine()
            Hover { ts.show(cwd) } c: {
                HStack(spacing: 8) { Text(">_").font(mono(11)).foregroundStyle(SwiftUI.Color.accent); Text(ts.all[cwd] == nil ? T("abrir terminal") : T("mostrar terminal")).foregroundStyle(SwiftUI.Color.dim); Spacer(minLength: 0) }.padding(.horizontal, 12).frame(height: 28)
            }
        }
    }
}
