import SwiftUI
import PingCore

// Estilo «Instrumento». Referencia visual: prototypes/index.html
extension Color {
    init(_ h: UInt32) { self.init(red: Double(h >> 16 & 255) / 255, green: Double(h >> 8 & 255) / 255, blue: Double(h & 255) / 255) }
/// Color que cambia solo con el modo de la ventana.
    init(_ dark: UInt32, light: UInt32) {
        self.init(nsColor: NSColor(name: nil) { a in NSColor(Color(a.bestMatch(from: [.aqua, .darkAqua]) == .aqua ? light : dark)) })
    }
    // Los tonos salen de los dos colores elegidos: ver Theme.swift.
    static var bg: Color { Theme.color(.bg) }; static var fg: Color { Theme.color(.fg) }; static var strong: Color { Theme.color(.strong) }; static var dim: Color { Theme.color(.dim) }
    static var hair: Color { Theme.color(.hair) }; static var off: Color { Theme.color(.off) }; static var hov: Color { Theme.color(.hov) }; static var acid: Color { Theme.color(.acid) }
    static var accent: Color { Theme.color(.accent) }; static var acidDim: Color { Theme.color(.acidDim) }; static var corner: Color { Theme.color(.corner) }; static var busy: Color { Theme.color(.busy) }
    static var head: Color { Theme.color(.head) }; static var grid: Color { Theme.color(.grid) }; static var code: Color { Theme.color(.code) }; static var quote: Color { Theme.color(.quote) }
    static var inverse: Color { Theme.color(.inverse) }; static var onAcid: Color { Theme.color(.onAcid) }; static var onAccent: Color { Theme.color(.onAccent) }
}
func mono(_ s: CGFloat, _ w: Font.Weight = .regular) -> Font { .system(size: s, weight: w, design: .monospaced) }
/// Letra de la interfaz. La monoespaciada queda para comandos, código, tiempos y contadores.
func ui(_ s: CGFloat, _ w: Font.Weight = .regular) -> Font { .custom("Helvetica Neue", fixedSize: s).weight(w) }
struct HLine: View { var body: some View { Color.hair.frame(height: 1) } }
struct VLine: View { var body: some View { Color.hair.frame(width: 1) } }

struct Clock: View {
    let since: Date
    var body: some View {
        TimelineView(.periodic(from: since, by: 1)) { c in
            let s = max(0, Int(c.date.timeIntervalSince(since)))
            Text(s < 3600 ? "\(s / 60):" + String(format: "%02d", s % 60) : s < 86400 ? "\(s / 3600)h\(String(format: "%02d", s % 3600 / 60))" : "\(s / 86400)d").font(mono(11))
        }
    }
}

struct Segments: View {
    @Environment(\.accessibilityReduceMotion) var still
    let st: St, n: Int, vertical: Bool
    init(_ st: St, _ n: Int, vertical: Bool = false) { self.st = st; self.n = n; self.vertical = vertical }
    var body: some View {
        if (st == .run || st == .wait) && !still {
            TimelineView(.periodic(from: .now, by: st == .run ? 0.11 : 0.34)) { bars(Int($0.date.timeIntervalSinceReferenceDate / (st == .run ? 0.11 : 0.34))) }
        } else { bars(2) }
    }
    // Un solo dibujo por barra: con muchas sesiones, una vista por segmento gastaba mucha CPU.
    func bars(_ k: Int) -> some View {
        let h = k % (n + 3)
        return Canvas { g, z in
            let gap = 2.0, d = ((vertical ? z.height : z.width) - gap * Double(n - 1)) / Double(n)
            for j in 0..<n {
                let o = Double(j) * (d + gap)
                g.fill(Path(vertical ? CGRect(x: 0, y: o, width: z.width, height: d) : CGRect(x: o, y: 0, width: d, height: z.height)), with: .color(color(vertical ? n - 1 - j : j, h, k)))
            }
        }.accessibilityHidden(true)
    }
    func color(_ i: Int, _ h: Int, _ k: Int) -> Color {
        switch st {
        case .run: i <= h && i > h - 4 ? .busy : .off
        case .wait: k % 3 < 2 ? .acid : .acidDim
        case .done: .fg
        case .error: i % 2 == 0 ? .fg : .off
        case .idle: .off
        }
    }
}

/// El estado de una sesión en marcha: una luz recorre las letras al ritmo de `Segments`. Solo cambia el color, así la palabra no se mueve.
struct Working: View {
    @Environment(\.accessibilityReduceMotion) var still
    let t: String; init(_ t: String) { self.t = t }
    var body: some View {
        if still { Text(t).foregroundStyle(Color.strong) }
        else { TimelineView(.periodic(from: .now, by: 0.11)) { Text(lit(Int($0.date.timeIntervalSinceReferenceDate / 0.11))) }.accessibilityElement(children: .ignore).accessibilityLabel(t) }
    }
    func lit(_ k: Int) -> AttributedString {
        let h = k % (t.count + 5) - 1   // los pasos de más son la pausa entre pasadas
        return t.enumerated().reduce(into: AttributedString()) { r, c in
            var a = AttributedString(String(c.element)); a.foregroundColor = c.offset == h ? .strong : abs(c.offset - h) == 1 ? .fg : .dim; r += a
        }
    }
}

struct Btn: View {
    let t: String, accent: Bool, act: () -> Void
    @State private var over = false
    init(_ t: String, accent: Bool = false, _ act: @escaping () -> Void) { self.t = t; self.accent = accent; self.act = act }
    var body: some View {
        Button(action: act) {
            Text(t).font(ui(13)).foregroundStyle(over ? (accent ? Color.onAccent : .inverse) : accent ? .accent : .fg)
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(over ? (accent ? Color.accent : .fg) : .clear).contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { over = $0 }
    }
}
/// «Aprobar todo» pide un segundo clic para encenderse; se apaga con uno.
struct AutoButton: View {
    @ObservedObject var s: Store; let id: String; var boxed = false
    @State private var sure = false
    var body: some View {
        let x = s.sessions[id], on = x?.free ?? false, own = x?.bypass == true && x?.auto != true
        let t = sure ? T("¿Seguro? Pulsa otra vez") : own ? T("Sin restricciones") : T("Aprobar todo")
        Group {
            if boxed {
                Hover(act: tap) { HStack(spacing: 8) { Text(on ? "■" : "□").foregroundStyle(Color.accent); Text(t).foregroundStyle(on || sure ? Color.accent : .dim).lineLimit(1); Spacer(minLength: 0) }.padding(.horizontal, 12).frame(height: 28) }.disabled(own)
            } else { Btn(t, accent: sure, tap) }
        }.help(own ? T("Claude está en modo sin restricciones: se cambia en la propia sesión") : T("Ping permite todo lo que pida esta sesión, sin preguntarte. Las preguntas y los planes te siguen llegando"))
    }
    func tap() {
        if s.sessions[id]?.auto == true { s.auto(id, false) }
        else if sure { sure = false; s.auto(id, true) }
        else { sure = true; DispatchQueue.main.asyncAfter(deadline: .now() + 3) { sure = false } }
    }
}
/// Terminar una sesión desde la lista: el primer clic pregunta, el segundo termina.
struct StopButton: View {
    @ObservedObject var s: Store; let x: Session
    @State private var sure = false
    var body: some View {
        if x.agent == .claude, x.pid != nil || s.demo {
            let n = T("Terminar «%@». Se retoma con claude --resume", x.title)
            Hover(act: tap) {
                if sure { Text(T("¿Terminar?")).font(ui(12, .medium)).foregroundStyle(Color.onAcid).padding(.horizontal, 8).frame(height: 22).background(Color.acid) }
                else { Image(systemName: "xmark").font(.system(size: 9, weight: .medium)).foregroundStyle(Color.dim).frame(width: 22, height: 22) }
            }.help(n).accessibilityLabel(sure ? T("¿Seguro? Pulsa otra vez") : n)
        }
    }
    func tap() {
        if sure { sure = false; s.stop(x.id) }
        else { sure = true; DispatchQueue.main.asyncAfter(deadline: .now() + 3) { sure = false } }
    }
}
struct Hover<C: View>: View {
    let act: () -> Void; @ViewBuilder let c: C
    @State private var over = false
    var body: some View {
        Button(action: act) { c.background(over ? Color.hov : .clear).contentShape(Rectangle()) }.buttonStyle(.plain).onHover { over = $0 }
    }
}
struct GridBG: View {
    var body: some View {
        Canvas { g, s in
            var p = Path()
            for x in stride(from: 11.5, to: s.width, by: 12) { p.move(to: .init(x: x, y: 0)); p.addLine(to: .init(x: x, y: s.height)) }
            for y in stride(from: 11.5, to: s.height, by: 12) { p.move(to: .init(x: 0, y: y)); p.addLine(to: .init(x: s.width, y: y)) }
            g.stroke(p, with: .color(.grid), lineWidth: 1)
        }
    }
}
struct Corners: View {
    var body: some View {
        Canvas { g, s in
            var p = Path(); let k = 7.0, w = s.width - 0.5, h = s.height - 0.5
            for (x, y, a, b) in [(0.5, 0.5, k, k), (w, 0.5, -k, k), (0.5, h, k, -k), (w, h, -k, -k)] {
                p.move(to: .init(x: x + a, y: y)); p.addLine(to: .init(x: x, y: y)); p.addLine(to: .init(x: x, y: y + b))
            }
            g.stroke(p, with: .color(.corner), lineWidth: 1)
        }.allowsHitTesting(false)
    }
}
/// Se ajusta al contenido hasta `max`; a partir de ahí se desplaza.
struct Fit<C: View>: View {
    let max: CGFloat; var flex = false   // flex: el alto lo reparte `Cap`
    @ViewBuilder let c: C
    @State private var h: CGFloat = 0
    var body: some View {
        ScrollView { c.frame(maxWidth: .infinity, alignment: .leading).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { h = $0 } }
            .scrollIndicators(flex ? .automatic : h > max ? .visible : .never).frame(height: flex ? nil : min(Swift.max(h, 1), max)).frame(minHeight: flex ? min(h, 60) : nil)
    }
}
/// Alto elegido por el usuario: exacto si `fill`, o el del contenido hasta ese máximo. Nunca menos de lo que el contenido necesita.
struct Cap: Layout {
    let max: CGFloat?, fill: Bool
    func sizeThatFits(proposal p: ProposedViewSize, subviews v: Subviews, cache: inout ()) -> CGSize {
        func at(_ h: CGFloat?) -> CGSize { v[0].sizeThatFits(.init(width: p.width, height: h)) }
        let z = at(nil); guard let max else { return z }
        return .init(width: z.width, height: Swift.max(fill ? max : min(z.height, max), at(0).height))
    }
    func placeSubviews(in b: CGRect, proposal p: ProposedViewSize, subviews v: Subviews, cache: inout ()) { v[0].place(at: b.origin, proposal: .init(b.size)) }
}
/// Ilumina el borde que se va a arrastrar.
struct Edge: View {
    @ObservedObject var s: Store
    var body: some View {
        if let g = s.grip {
            let both = g.x != 0 && g.y != 0, k: CGFloat? = both ? 14 : nil
            let at = Alignment(horizontal: g.x < 0 ? .leading : g.x > 0 ? .trailing : .center, vertical: g.y < 0 ? .bottom : g.y > 0 ? .top : .center)
            ZStack(alignment: at) {
                Color.clear
                if g.x != 0 { Color.accent.frame(width: 2, height: k) }
                if g.y != 0 { Color.accent.frame(width: k, height: 2) }
            }.allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

struct Root: View {
    @ObservedObject var s: Store
    let corner: Alignment, onSize: (CGSize) -> Void
    var body: some View {
        content.id([s.lang.rawValue, s.darkPair.text, s.lightPair.text]).fixedSize()   // al cambiar de idioma o de colores se redibuja todo
           .foregroundStyle(Color.fg)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { onSize($0) }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: corner)
            .background(Color.bg)
            .overlay(Rectangle().strokeBorder(Color.hair)).overlay(Corners().id([s.darkPair, s.lightPair])).overlay(Edge(s: s))
            .contextMenu {
                Button(s.vertical ? T("Poner en horizontal") : T("Poner en vertical")) { s.vertical.toggle() }
                Button(s.light ? T("Modo oscuro") : T("Modo claro")) { s.light.toggle() }
                if s.resized { Button(T("Tamaño automático")) { s.unsize() } }
                Toggle(T("Sonido cuando te necesitan"), isOn: $s.sound)
                if s.demo { Menu(T("Estados de la demo")) { ForEach(Demo.scenes, id: \.self) { n in Button(n) { Demo.load(s, n) } } } }
                Divider()
                Button(T("Salir de Ping")) { s.terms.quit() }
            }
    }
    @ViewBuilder var content: some View {
        if s.mode == .card, let r = s.requests.first { Card(s: s, r: r, x: s.sessions[r.session] ?? Session(id: r.session, agent: r.agent)).id(r.id) }
        else if s.mode == .panel { if s.settings { Config(s: s) } else if let m = s.sending { CloudSend(s: s, m: m).id(m.id) } else if let c = s.creating { NewSession(s: s, cwd: c).id(c) } else if let id = s.selected, let x = s.sessions[id] { Detail(s: s, x: x).id(id) } else if let p = s.project { ProjectTerm(s: s, cwd: p).id(p) } else { Panel(s: s) } }
        else { Mini(s: s) }
    }
}

struct Mini: View {
    @ObservedObject var s: Store
    var body: some View {
        let run = s.count(.run), wait = s.count(.wait), done = s.count(.done), err = s.count(.error), v = s.vertical
        let st: St = run > 0 && done + err == 0 || wait > 0 && run > 0 ? .run : done > 0 ? .done : err > 0 ? .error : .idle
        let l = v ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        let p = { (n: CGFloat) in (n * s.pill).rounded() }
        let a = v ? AnyLayout(VStackLayout(spacing: p(7))) : AnyLayout(HStackLayout(spacing: p(6)))
        Button { s.show() } label: {
            l {
                a { Segments(st, 4, vertical: v).frame(width: p(v ? 16 : 22), height: p(v ? 18 : 10)); Text(String(format: "%02d", run)) }
                    .foregroundStyle(run > 0 ? Color.fg : .dim).frame(width: p(v ? 40 : 56), height: p(v ? 52 : 28))
                if v { HLine() } else { VLine() }
                a {
                    if wait > 0 { Text("▲"); Text(String(format: "%02d", wait)) }
                    else if done > 0 { Text(T("FIN")).bold() } else if err > 0 { Text(T("ERR")).bold() }
                    else { Text("△"); Text("00") }
                }
                .foregroundStyle(wait > 0 ? Color.onAcid : done > 0 ? .accent : err > 0 ? .fg : .dim)
                .frame(width: p(v ? 40 : 55), height: p(v ? 52 : 28)).background(wait > 0 ? Color.acid : .clear)
            }.font(mono(12 * s.pill)).contentShape(Rectangle())
        }.buttonStyle(.plain)
        .accessibilityLabel(T("Ping: %@ trabajando, %@ te esperan, %@ terminados", run, wait, done))
    }
}

/// Sesiones que te esperan, delante del nombre: el mismo número que el ▲ de `Mini`.
struct Pending: View {
    @ObservedObject var s: Store
    var body: some View {
        let n = s.count(.wait), t = T("Sesiones que te esperan: %@", n)
        Text("(\(n))").fontWeight(.medium).monospacedDigit().foregroundStyle(n > 0 ? Color.accent : .dim).fixedSize().help(t).accessibilityLabel(t)
    }
}

struct Tools: View {
    @ObservedObject var s: Store
    var body: some View {
        HStack(spacing: 6) {
            Hover { let form = NSEvent.modifierFlags.contains(.option); Files.folder { s.new($0, form: form) } } c: { Text("+").foregroundStyle(Color.dim).frame(width: 20, height: 22) }.help(T("Nueva sesión en otra carpeta") + ". " + T("Con ⌥: escribir el prompt aquí o elegir el modo")).accessibilityLabel(T("Nueva sesión en otra carpeta"))
            Hover { s.vertical.toggle() } c: {
                Rectangle().strokeBorder(Color.dim).frame(width: s.vertical ? 12 : 6, height: s.vertical ? 6 : 12).frame(width: 24, height: 22)
            }.help(s.vertical ? T("Poner en horizontal") : T("Poner en vertical"))
            Hover { s.collapse() } c: { Text(T("ocultar")).foregroundStyle(Color.dim).frame(height: 22) }.help(s.shortcut.map { T("Atajo para minimizar o abrir: %@", $0.name) } ?? "")
        }
    }
}

struct Panel: View {
    @ObservedObject var s: Store; @ObservedObject var ts: Terminals
    init(s: Store) { self.s = s; ts = s.terms }
    var body: some View {
        let ps = s.projects
        if s.vertical {
            Cap(max: s.h, fill: true) { VStack(spacing: 0) {
                HStack { name; Spacer(); HStack(spacing: 0) { Gear(s: s); Power(s: s) }.padding(.trailing, -4); Tools(s: s) }.padding(.horizontal, 12).frame(height: 30)
                if ps.isEmpty { HLine(); empty.frame(height: 60) }
                Fit(max: 480, flex: s.h != nil) { VStack(spacing: 0) { ForEach(ps) { p in
                    HLine(); header(p); HLine().opacity(0.5)
                    ForEach(p.sessions) { x in
                        Hover { s.select(x.id) } c: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) { head(x) }.frame(maxWidth: .infinity, alignment: .leading)
                                Segments(x.st, 10).frame(width: 74, height: 10)
                                Clock(since: x.since).foregroundStyle(x.st == .wait ? Color.accent : .dim).frame(width: 46, alignment: .trailing)
                            }.padding(.leading, 12).padding(.trailing, 34).frame(height: 48)
                        }.overlay(alignment: .trailing) { StopButton(s: s, x: x).padding(.trailing, 6) }
                    }
                    ForEach(p.away) { a in AwayRow(s: s, a: a) }
                } } }
            }.font(ui(13)).frame(width: s.w ?? 340) }
        } else {
            let w = ps.reduce(CGFloat(0)) { $0 + CGFloat(max(1, $1.sessions.count + $1.away.count)) * 175 + 1 }
            HStack(spacing: 0) {
                VStack(alignment: .leading) { HStack { name; Spacer(); HStack(spacing: 0) { Gear(s: s); Power(s: s) }.padding(.vertical, -4).padding(.trailing, -6) }; Spacer(); Tools(s: s).padding(.leading, -6) }.padding(.horizontal, 12).padding(.vertical, 10).frame(width: 144, alignment: .leading)
                if ps.isEmpty { VLine(); empty.frame(width: s.w.map { $0 - 145 } ?? 260) }
                ScrollView(.horizontal, showsIndicators: false) { LazyHStack(spacing: 0) { ForEach(ps) { p in
                    VLine()
                    VStack(spacing: 0) {
                        header(p); HLine().opacity(0.5)
                        HStack(spacing: 0) {
                            ForEach(p.sessions) { x in
                                Hover { s.select(x.id) } c: {
                                    VStack(alignment: .leading, spacing: 0) {
                                        VStack(alignment: .leading, spacing: 2) { head(x) }
                                        Spacer(); Segments(x.st, 10).frame(height: 10); Spacer()
                                        Clock(since: x.since).foregroundStyle(x.st == .wait ? Color.accent : .dim)
                                    }.padding(.horizontal, 12).padding(.vertical, 9).frame(width: 175, height: 87, alignment: .leading)
                                }.overlay(alignment: .bottomTrailing) { StopButton(s: s, x: x).padding(.trailing, 6).padding(.bottom, 5) }
                            }
                            ForEach(p.away) { a in AwayRow(s: s, a: a) }
                        }.frame(height: 87)
                    }.frame(width: CGFloat(max(1, p.sessions.count + p.away.count)) * 175)
                } } }.frame(width: ps.isEmpty ? 0 : s.w.map { $0 - 144 } ?? min(w, 880))
            }.font(ui(13)).frame(height: 112)
        }
    }
    var name: some View { HStack(spacing: 5) { Pending(s: s); Text("Ping").fontWeight(.medium).fixedSize() } }
    var empty: some View { Text(T("Ningún agente abierto")).foregroundStyle(Color.dim).frame(maxWidth: .infinity) }
    func header(_ p: Project) -> some View {
        let live = ts.all.contains { k, _ in k == p.id || Place.project(k) == p.id }
        return HStack(spacing: 8) {
            Text(p.name).foregroundStyle(p.sessions.contains { $0.st == .wait } ? Color.accent : .fg).lineLimit(1).truncationMode(.head).help(p.id)
            Spacer(minLength: 0)
            if !p.id.isEmpty { Hover { s.new(p.id, form: NSEvent.modifierFlags.contains(.option)) } c: { Text(s.opening == p.id ? "…" : "+").foregroundStyle(Color.dim).frame(width: 22, height: 22) }.help(T("Nueva sesión en %@", p.name) + ". " + T("Con ⌥: escribir el prompt aquí o elegir el modo")).accessibilityLabel(T("Nueva sesión en %@", p.name)) }
            if !p.id.isEmpty { Hover { s.terminal(p) } c: { Text(">_").font(mono(11)).foregroundStyle(live ? Color.accent : .dim).frame(width: 26, height: 22) }.help(T("Terminal en %@", p.name)) }
        }.padding(.leading, 12).padding(.trailing, 6).frame(height: 24).background(Color.head)
    }
    @ViewBuilder func head(_ x: Session) -> some View {
        Text(x.title).fontWeight(.medium).foregroundStyle(Color.strong).lineLimit(1).help(x.title)
        HStack(spacing: 5) {
            if x.free { Text("■").font(ui(9)).foregroundStyle(Color.accent).help(x.auto ? T("Ping aprueba todo") : T("Sin restricciones")).accessibilityLabel(T("Aprueba todo")) }
            Text(x.notice ?? x.agent.label + (x.tree.map { " / \($0)" } ?? "")).foregroundStyle(Color.dim).lineLimit(1).truncationMode(.middle).help(x.treeHelp)
        }
    }
}

/// Terminal de un proyecto, abierta desde su cabecera.
struct ProjectTerm: View {
    @ObservedObject var s: Store; let cwd: String
    var body: some View {
        VStack(spacing: 0) {
            HStack { Text((cwd as NSString).lastPathComponent).foregroundStyle(Color.strong).lineLimit(1).help(cwd); Spacer(); Hover { s.project = nil } c: { Text(T("volver")).foregroundStyle(Color.dim).frame(height: 22) } }.padding(.horizontal, 12).frame(height: 30)
            TermPane(s, cwd, width: s.w ?? (s.vertical ? 560 : 704), height: s.h.map { $0 - 57 })
        }.font(ui(13)).frame(width: s.w ?? (s.vertical ? 560 : 704))
    }
}

/// Empezar una sesión de Claude: carpeta, modo plan y primer prompt.
struct NewSession: View {
    @ObservedObject var s: Store; let cwd: String
    @State private var plan: Bool
    @State private var free: Bool
    /// Parte del modo con el que VS Code abre las sesiones.
    init(s: Store, cwd: String) { self.s = s; self.cwd = cwd; _plan = State(initialValue: s.editors.mode == "plan"); _free = State(initialValue: s.editors.mode == "bypassPermissions") }
    var body: some View {
        VStack(spacing: 0) {
            HStack { Text(T("Nueva sesión")).fontWeight(.medium).foregroundStyle(Color.strong); Spacer(); Hover { s.creating = nil } c: { Text(T("volver")).foregroundStyle(Color.dim).frame(height: 22) } }.padding(.horizontal, 12).frame(height: 30)
            HLine(); Facts([(T("agente"), "Claude"), (T("carpeta"), (cwd as NSString).lastPathComponent)]).help(cwd); HLine()
            if s.opening != nil { Text(T("Abriendo VS Code…")).foregroundStyle(Color.dim).padding(.horizontal, 12).padding(.vertical, 11).frame(maxWidth: .infinity, alignment: .leading) }
            else { Input(placeholder: T("Primer prompt"), focus: true, fill: false, attach: (s, cwd, { s.note = $0 }), keep: (s, "+" + cwd)) { go($0, $1) } }
            Text(!s.fits(plan: plan, free: free) ? (Jump.installed ? T("En una terminal de Ping: VS Code no deja elegir el modo desde fuera") : T("En una terminal de Ping")) : T("En VS Code: el prompt queda escrito, pulsa Intro allí"))
                .foregroundStyle(Color.dim).padding(.horizontal, 12).padding(.bottom, 8).frame(maxWidth: .infinity, alignment: .leading)
            if let note = s.note { Text(note).foregroundStyle(Color.accent).padding(.horizontal, 12).padding(.bottom, 8).frame(maxWidth: .infinity, alignment: .leading) }
            HLine()
            HStack(spacing: 0) {
                Check(T("Modo plan"), plan) { plan.toggle(); free = false }.help(T("Claude propone un plan y espera a que lo apruebes"))
                VLine(); Check(T("Sin restricciones"), free) { free.toggle(); plan = false }.help(T("Claude no pide permiso para nada. La primera vez te pide aceptarlo en la terminal"))
            }.frame(height: 34)
            HLine(); Btn(s.retry != nil ? T("Reintentar") : T("Abrir sin prompt")) { if let r = s.retry { r() } else { go("", []) } }.frame(height: 34)
        }.font(ui(13)).frame(width: s.vertical ? max(340, s.w ?? 340) : s.w ?? 460)
    }
    func go(_ t: String, _ f: [URL]) { s.unsent["+" + cwd] = nil; s.start(t, in: cwd, plan: plan, free: free, files: f) }
}
/// Qué va a salir del Mac, antes de que salga.
struct CloudSend: View {
    @ObservedObject var s: Store; let m: Sending
    var body: some View {
        let c = m.cargo
        VStack(spacing: 0) {
            HStack { Text(T("Seguir en la nube")).fontWeight(.medium).foregroundStyle(Color.strong); Spacer(); if !m.busy { Hover { s.sending = nil } c: { Text(T("volver")).foregroundStyle(Color.dim).frame(height: 22) } } }.padding(.horizontal, 12).frame(height: 30)
            HLine(); Facts([(T("sesión"), s.sessions[m.id]?.title ?? ""), ("GitHub", c.repo.isEmpty ? "…" : c.repo)]).help(c.repo); HLine()
            switch m.step {
            case .checking: say(T("Mirando qué hay que enviar…"), .dim)
            case let .working(t): say(t, .fg)
            case let .failed(t): say(t, .accent); say(T("No ha cambiado nada en tu carpeta."), .dim); HLine(); Btn(T("Reintentar")) { s.toCloud(m.id) }.frame(height: 34)
            case .ready:
                if c.open != false { say(c.open == true ? T("Este repositorio es público: cualquiera podrá ver lo que envíes.") : T("No he podido saber si el repositorio es público. Si lo es, cualquiera podrá ver lo que envíes."), .accent); HLine() }
                Fit(max: 190) { VStack(alignment: .leading, spacing: 0) {
                    head(T("Se sube a una rama nueva de GitHub"))
                    if c.ahead > 0 { item(c.ahead == 1 ? T("1 commit sin subir") : T("%@ commits sin subir", c.ahead)) }
                    ForEach(c.changed, id: \.self) { item($0) }
                    if c.ahead == 0, c.changed.isEmpty { item(T("Nada nuevo: ya está todo en GitHub")) }
                    if !c.untracked.isEmpty {
                        head(T("Archivos nuevos: marca los que quieras enviar"))
                        ForEach(c.untracked, id: \.self) { f in Check(f, m.picked.contains(f)) { s.tick(f) }.frame(height: 24).help(f) }
                    }
                } }
                HLine(); Input(placeholder: T("Qué debe hacer allí (opcional)"), focus: false, fill: false, attach: nil, keep: (s, "cloud" + m.id)) { t, _ in s.unsent["cloud" + m.id] = (t, []); s.ship() }
                Text(T("Claude recibe un resumen de la conversación, no la conversación entera.")).foregroundStyle(Color.dim).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 12).padding(.bottom, 8).frame(maxWidth: .infinity, alignment: .leading)
                HLine(); Btn(T("Enviar a la nube"), accent: true) { s.ship() }.frame(height: 34)
            }
        }.font(ui(13)).frame(width: s.vertical ? max(340, s.w ?? 340) : s.w ?? 460)
    }
    func say(_ t: String, _ c: Color) -> some View { Text(t).foregroundStyle(c).fixedSize(horizontal: false, vertical: true).textSelection(.enabled).padding(.horizontal, 12).padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading) }
    func head(_ t: String) -> some View { Text(t).font(ui(11)).foregroundStyle(Color.dim).padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 24, alignment: .leading).background(Color.head) }
    func item(_ t: String) -> some View { Text(t).lineLimit(1).truncationMode(.middle).padding(.horizontal, 12).frame(height: 24).help(t) }
}
/// Una sesión que sigue en la nube: se abre en claude.ai o se trae al Mac. Ping no sabe si está trabajando.
struct AwayRow: View {
    @ObservedObject var s: Store; let a: Away
    var body: some View {
        if s.vertical {
            HStack(spacing: 8) { text; Spacer(minLength: 0); buttons }.padding(.leading, 12).padding(.trailing, 6).frame(height: 48)
        } else {
            VStack(alignment: .leading, spacing: 0) { text; Spacer(); HStack(spacing: 0) { Spacer(minLength: 0); buttons } }.padding(.leading, 12).padding(.trailing, 6).padding(.top, 9).padding(.bottom, 5).frame(width: 175, height: 87, alignment: .leading)
        }
    }
    var text: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) { Image(systemName: "cloud").font(.system(size: 11)).foregroundStyle(Color.accent); Text(a.title).fontWeight(.medium).foregroundStyle(Color.strong).lineLimit(1) }
            Text(a.note ?? T("en la nube")).foregroundStyle(a.note == nil ? Color.dim : .accent).lineLimit(1)
        }.help((a.note.map { $0 + "\n" } ?? "") + a.title + "\n" + a.repo + " · " + a.branch).accessibilityElement(children: .combine)
    }
    @ViewBuilder var buttons: some View {
        small(T("abrir")) { if !s.demo { NSWorkspace.shared.open(a.url) } }.help(T("Abrir en claude.ai"))
        small(T("traer")) { s.bringBack(a.id) }.help(T("Traer al Mac: descarga la rama en su propia carpeta y abre allí la conversación"))
        Hover { s.forget(a.id) } c: { Image(systemName: "xmark").font(.system(size: 9, weight: .medium)).foregroundStyle(Color.dim).frame(width: 22, height: 22) }.help(T("Quitar de la lista. No borra la sesión, la rama ni la carpeta")).accessibilityLabel(T("Quitar %@", a.title))
    }
    func small(_ t: String, _ act: @escaping () -> Void) -> some View { Hover(act: act) { Text(t).foregroundStyle(Color.fg).fixedSize().padding(.horizontal, 6).frame(height: 22) } }
}
struct Check: View {
    let t: String, on: Bool, pair: Pair?, act: () -> Void
    init(_ t: String, _ on: Bool, pair: Pair? = nil, _ act: @escaping () -> Void) { self.t = t; self.on = on; self.pair = pair; self.act = act }
    var body: some View {
        Hover(act: act) { HStack(spacing: 8) { Text(on ? "■" : "□").foregroundStyle(Color.accent); if let pair { Swatch(colors: [pair.bg, pair.accent]) }; Text(t).lineLimit(1).truncationMode(.middle) }.padding(.horizontal, 12).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading) }
            .accessibilityLabel(t).accessibilityAddTraits(on ? .isSelected : [])
    }
}
struct Gear: View {
    @ObservedObject var s: Store
    var body: some View { IconButton(icon: "gearshape", name: T("Configuración"), size: 12, tint: .dim) { s.settings = true } }
}
/// Cierra Ping del todo: deja de escuchar a los agentes hasta que se vuelva a abrir.
struct Power: View {
    @ObservedObject var s: Store
    var body: some View { IconButton(icon: "power", name: T("Salir de Ping: deja de escuchar a los agentes"), size: 12, tint: .dim) { s.terms.quit() } }
}
/// Idioma de Ping, atajo, sus dos colores y sonido del aviso. Cada sonido suena al elegirlo.
struct Config: View {
    @ObservedObject var s: Store
    @State private var bad: String?   // archivo que no se pudo usar
    @ObservedObject private var keys = HotKey.shared
    init(s: Store) { self.s = s }
    var body: some View {
        let n = s.vertical ? 3 : 5, all: [String?] = [nil] + Store.tones
        VStack(spacing: 0) {
            HStack { Text(T("Configuración")).fontWeight(.medium).foregroundStyle(Color.strong); Spacer(); Hover { s.settings = false } c: { Text(T("volver")).foregroundStyle(Color.dim).frame(height: 22) } }.padding(.horizontal, 12).frame(height: 30)
            title(T("Idioma"))
            HStack(spacing: 0) { ForEach(Lang.allCases, id: \.self) { l in if l != Lang.allCases.first { VLine() }; Check(l.name, s.lang == l) { s.lang = l } } }.frame(height: 32)
            title(T("Atajo para minimizar o abrir Ping")); keyRow(.toggle)
            title(T("Dictar: pulsa el atajo, o mantenlo mientras hablas")); keyRow(.speak); HLine()
            HStack(spacing: 0) { ForEach(Tongue.allCases, id: \.self) { l in if l != .auto { VLine() }; Check(l == .auto ? T("Automático") : l == .es ? "Español" : "English", s.tongue == l) { s.voice.cancel(); s.tongue = l } } }.frame(height: 32)
                .help(T("En automático, Ping reconoce si cada dictado es en español o en inglés"))
            HLine(); Check(T("Enviar a los 3 segundos de parar"), s.autosend) { s.autosend.toggle() }.frame(height: 32).help(T("Solo a sesiones abiertas. Se cancela con Esc, un clic, el atajo o al escribir"))
            title(s.light ? T("Colores del modo claro") : T("Colores del modo oscuro"))
            let ps = Pair.presets(light: s.light)
            ForEach(Array(stride(from: 0, to: ps.count, by: n)), id: \.self) { i in
                HStack(spacing: 0) { ForEach(i..<i + n, id: \.self) { j in
                    if j > i { VLine() }
                    if j < ps.count { Check(ps[j].name, s.pair == ps[j].pair, pair: ps[j].pair) { Picker.shared.close(); s.pair = ps[j].pair } } else { Color.clear }
                } }.frame(height: 30)
                HLine()
            }
            HStack(spacing: 0) {
                well(T("Fondo"), \.bg); VLine(); well(T("Acento"), \.accent)
                if s.pair != .original(light: s.light) {
                    VLine(); Hover { Picker.shared.close(); s.pair = .original(light: s.light) } c: { Text(T("restablecer")).foregroundStyle(Color.dim).padding(.horizontal, 12).frame(maxHeight: .infinity) }
                }
            }.frame(height: 32)
            title(T("Sonido cuando te necesitan"))
            ForEach(Array(stride(from: 0, to: all.count, by: n)), id: \.self) { i in
                if i > 0 { HLine() }
                HStack(spacing: 0) { ForEach(i..<i + n, id: \.self) { j in
                    if j > i { VLine() }
                    if j < all.count { Check(all[j] ?? T("Ninguno"), all[j] == nil ? !s.sound : s.sound && s.tone == all[j]) { bad = nil; s.choose(all[j]) } } else { Color.clear }
                } }.frame(height: 30)
            }
            HLine()
            HStack(spacing: 0) {
                if let f = s.file {
                    Check(f.lastPathComponent, s.sound && s.tone == Store.own) { bad = nil; s.choose(Store.own) }.help(f.lastPathComponent)
                    Hover(act: pick) { Text(T("cambiar")).foregroundStyle(Color.dim).padding(.horizontal, 12).frame(maxHeight: .infinity) }
                } else { Check(T("Elegir archivo…"), false, pick) }
            }.frame(height: 32)
            if let bad { Text(T("No se puede usar «%@»: macOS no lo reproduce o no se pudo copiar", bad)).foregroundStyle(Color.accent).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 12).padding(.bottom, 8).frame(maxWidth: .infinity, alignment: .leading) }
        }.font(ui(13)).frame(width: s.vertical ? max(340, s.w ?? 340) : s.w ?? 560).onDisappear { keys.stop() }
    }
    @ViewBuilder func keyRow(_ a: HotKey.Action) -> some View {
        let on = keys.recording == a, k = s[a]
        HStack(spacing: 0) {
            Hover { keys.record(a, s) } c: {
                Text(on ? T("Pulsa las teclas, o Esc para cancelar") : k?.name ?? T("Sin atajo")).foregroundStyle(on ? Color.accent : k == nil ? .dim : .fg).lineLimit(1)
                    .padding(.horizontal, 12).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }.help(T("Cambiar el atajo"))
            if k != nil { VLine(); small(T("quitar")) { keys.set(a, nil, s) } }
            if k != a.standard { VLine(); small(T("restablecer")) { keys.set(a, a.standard, s) } }
        }.frame(height: 32)
        if let n = keys.notes[a] { Text(n).foregroundStyle(Color.accent).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 12).padding(.bottom, 8).frame(maxWidth: .infinity, alignment: .leading) }
    }
    func small(_ t: String, _ act: @escaping () -> Void) -> some View { Hover(act: act) { Text(t).foregroundStyle(Color.dim).padding(.horizontal, 12).frame(maxHeight: .infinity) } }
    /// Uno de los dos colores: al pulsarlo se abre el selector de macOS.
    func well(_ t: String, _ part: WritableKeyPath<Pair, UInt32>) -> some View {
        Hover { Picker.shared.open(s, part) } c: { HStack(spacing: 8) { Swatch(colors: [s.pair[keyPath: part]]); Text(t).lineLimit(1) }.padding(.horizontal, 12).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading) }
            .help(T("Elegir otro color")).accessibilityLabel(t)
    }
    func pick() { Files.sound(over: s.panel) { u in bad = s.load(u) ? nil : u.lastPathComponent } }
    func title(_ t: String) -> some View {
        VStack(spacing: 0) { HLine(); Text(t).font(ui(11)).foregroundStyle(Color.dim).padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 24, alignment: .leading).background(Color.head); HLine().opacity(0.5) }
    }
}
/// Amplía o reduce la zona de lectura.
struct SizeButton: View {
    @ObservedObject var s: Store; var tint = Color.dim
    var body: some View {
        let n = s.big ? T("Reducir la lectura") : T("Ampliar la lectura")
        Button { s.big.toggle(); s.size = .zero } label: {
            Image(systemName: s.big ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right").font(.system(size: 11, weight: .medium)).foregroundStyle(tint).frame(width: 24, height: 22).contentShape(Rectangle())
        }.buttonStyle(.plain).help(n).accessibilityLabel(n)
    }
}

struct Field: View {
    let placeholder: String, focus: Bool, fill: Bool, keep: (s: Store, key: String)
    var grow: (CGFloat) -> Void = { _ in }
    let send: (String) -> Void
    var body: some View { Input(placeholder: placeholder, focus: focus, fill: fill, attach: nil, keep: keep, grow: grow) { t, _ in send(t) } }
}
/// Campo del prompt con adjuntos. `attach` es la sesión a la que van.
struct Prompter: View {
    @ObservedObject var s: Store; let x: Session, fill: Bool
    var grow: (CGFloat) -> Void = { _ in }
    var body: some View { Input(placeholder: fill ? T("Escribe aquí") : T("Escribe un prompt"), focus: s.popped != x.id, fill: fill, attach: (s, x.cwd, { s.sessions[x.id]?.notice = $0 }), keep: (s, x.id), grow: grow, cloud: x.agent == .claude ? { s.toCloud(x.id) } : nil) { t, f in s.send(t, to: x.id, files: f) } }
}
struct Input: View {
    let placeholder: String, focus: Bool, fill: Bool, attach: (s: Store, cwd: String, note: (String) -> Void)?, keep: (s: Store, key: String)
    var grow: (CGFloat) -> Void = { _ in }   // alto que necesita, para que la tarjeta horizontal no lo corte
    var cloud: (() -> Void)?   // llevar la sesión a la nube: solo abre la pantalla que enseña qué se envía
    let send: (String, [URL]) -> Void
    @State private var t = ""
    @State private var files: [URL] = []
    @State private var drop = false
    @State private var shown = ""   // clave de lo que hay en el campo
    @State private var me = UUID()   // este campo, para el dictado
    @FocusState private var on: Bool
    var voice: Voice { keep.s.voice }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                Text(">").font(mono(12)).foregroundStyle(Color.accent)
                TextField("", text: $t, axis: .vertical).textFieldStyle(.plain).foregroundStyle(Color.strong).tint(.accent)
                    .lineLimit(1...4).fixedSize(horizontal: false, vertical: true).focused($on).onSubmit(go)
                    .background(alignment: .leading) { if t.isEmpty { Text(placeholder).foregroundStyle(Color.dim).lineLimit(1).allowsHitTesting(false) } }.accessibilityLabel(placeholder)
                HStack(spacing: 0) {
                    MicButton(s: keep.s, v: voice, id: me)
                    if let a = attach {
                        IconButton(icon: "paperclip", name: T("Adjuntar archivo")) { Files.pick(from: a.cwd, over: a.s.panel) { add($0); on = true } }
                        if let cloud { IconButton(icon: "cloud", name: T("Seguir en la nube: continúa con el Mac cerrado y la ves en la app de Claude del móvil")) { cloud() } }
                        IconButton(icon: "camera.viewfinder", name: T("Capturar pantalla: arrastra para elegir la zona, o pulsa Espacio para una ventana")) {
                            Files.capture(hiding: a.s.panel) { r in
                                switch r {
                                case let .ok(u): add([u]); on = true
                                case .denied: a.note(T("Falta el permiso de grabación de pantalla"))
                                case .cancelled: on = true
                                }
                            }
                        }
                    }
                }
            }
            VoiceLine(v: voice, id: me)
            if !files.isEmpty { ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 5) { ForEach(files, id: \.self) { u in Chip(url: u) { files.removeAll { $0 == u } } } } }.frame(height: 22) }
        }.font(ui(13)).padding(.leading, 12).padding(.trailing, 6).padding(.vertical, 6)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { grow($0) }.onDisappear { grow(0) }
            .frame(maxHeight: fill ? .infinity : nil).background(on || drop ? Color.hov : .clear)
            .overlay { if drop { Rectangle().strokeBorder(Color.accent) } }
            .onDrop(of: attach == nil ? [] : [.fileURL], isTargeted: $drop) { ps in
                for p in ps { _ = p.loadObject(ofClass: URL.self) { u, _ in if let u { DispatchQueue.main.async { add([u]) } } } }
                return true
            }
            .onAppear { load(); if focus { DispatchQueue.main.async { on = true } }
                voice.enter(.init(id: me, auto: keep.s.sessions[keep.key] != nil, read: { t }, write: { t = $0 }, focus: { on = true }, send: go)) }
            .onDisappear { voice.leave(me) }
            .onChange(of: keep.key) { if voice.target == me { voice.cancel() }; load() }   // ya es otra pregunta
            .onChange(of: t) { save(); voice.typed(me, t) }.onChange(of: files) { save() }
    }
    func load() { let u = keep.s.unsent[keep.key]; t = u?.text ?? ""; files = u?.files ?? attach?.s.demoFiles ?? []; shown = keep.key }
    func save() { guard shown == keep.key else { return }; keep.s.unsent[keep.key] = t.isEmpty && files.isEmpty ? nil : (t, files) }
    func add(_ u: [URL]) { for x in u where !files.contains(x) { files.append(x) } }
    func go() {
        let v = t, f = files
        guard !f.isEmpty || !v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if voice.target == me { voice.cancel() }
        t = ""; files = []; save(); send(v, f)
    }
}

struct MicButton: View {
    @ObservedObject var s: Store; @ObservedObject var v: Voice; let id: UUID
    var body: some View {
        let on = v.target == id && v.state == .listening
        IconButton(icon: on ? "mic.fill" : "mic", name: on ? T("Parar el dictado") : T("Dictar") + (s.dictate.map { " (\($0.name))" } ?? ""), tint: on ? .accent : .fg) { v.tap() }
    }
}
/// Qué está haciendo el dictado, debajo del texto.
struct VoiceLine: View {
    @ObservedObject var v: Voice; let id: UUID
    var text: String? {
        guard v.target == id else { return v.note }
        switch v.state {
        case .idle: return nil
        case .listening: return T("Escuchando… Esc para parar")
        case .finishing: return T("Transcribiendo…")
        case .sending(let n): return T("Se envía en %@… Esc para cancelar", n)
        }
    }
    var body: some View { if let text { Text(text).font(ui(12)).monospacedDigit().foregroundStyle(Color.accent).fixedSize(horizontal: false, vertical: true) } }
}

struct Detail: View {
    @ObservedObject var s: Store; @ObservedObject var ts: Terminals; let x: Session
    init(s: Store, x: Session) { self.s = s; ts = s.terms; self.x = x }
    var wide: CGFloat { s.w ?? (s.big ? 640 : ts.shown.contains(x.cwd) ? 560 : 340) }
    /// Con un alto elegido, la terminal se queda con algo menos de la mitad.
    var termHigh: CGFloat? { s.h.map { max(90, ($0 * 0.45).rounded() - 27) } }
    var term: CGFloat { ts.shown.contains(x.cwd) ? 260 : 30 }
    var last: String {
        guard let l = x.last, !l.isEmpty else { return T("Aún no hay mensajes.") }
        return l.utf8.count > Card.cap ? String(l.prefix(Card.cap)) + "\n\n" + T("… *Recortado: ve allí para leerlo entero.*") : l
    }
    @State private var h: CGFloat = 0   // alto del mensaje en horizontal
    @State private var need: CGFloat = 0   // alto de lo que se está escribiendo
    var body: some View {
        if s.vertical {
            Cap(max: s.h, fill: true) { VStack(spacing: 0) {
                HStack(spacing: 12) { HStack(spacing: 5) { Pending(s: s); Text(x.title).fontWeight(.medium).foregroundStyle(Color.strong).lineLimit(1) }; Spacer(minLength: 0); link(T("ir allí")) { s.open(x.id) }; ThemeButton(s: s).padding(.horizontal, -6); SizeButton(s: s).padding(.horizontal, -6); link(T("volver")) { s.back() } }.padding(.horizontal, 12).frame(height: 30)
                HLine(); Facts([(T("agente"), x.agent.label), (T("repo"), x.repo), (T("estado"), x.st.word)], live: x.st == .run ? 2 : nil); HLine(); Tree(x: x)
                Fit(max: s.big ? s.tall(minus: term + 170) : 260, flex: s.h != nil) { MarkdownView(last, cwd: x.cwd).padding(12) }.background(GridBG())
                if let n = x.notice { Text(n).foregroundStyle(Color.accent).padding(.horizontal, 12).padding(.bottom, 8).frame(maxWidth: .infinity, alignment: .leading) }
                HLine(); Prompter(s: s, x: x, fill: false)
                HLine(); AutoButton(s: s, id: x.id, boxed: true)
                TermButton(ts: ts, cwd: x.cwd); TermPane(s, x.cwd, width: wide, height: termHigh)
            }.font(ui(13)).frame(width: wide) }
        } else {
            Cap(max: s.h, fill: true) { VStack(spacing: 0) { HStack(spacing: 0) {
                VStack(alignment: .leading) { link("< " + T("volver"), .fg) { s.back() }; Spacer(); HStack(spacing: 6) { link(T("ir allí")) { s.open(x.id) }; ThemeButton(s: s).padding(.vertical, -4) }; Clock(since: x.since) }.padding(.horizontal, 12).padding(.vertical, 10).frame(width: 92, alignment: .leading)
                VLine()
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 5) { Pending(s: s); Text(x.notice ?? x.title).foregroundStyle(x.notice == nil ? Color.dim : .accent).lineLimit(1); Spacer(minLength: 0); SizeButton(s: s).padding(.vertical, -4).padding(.trailing, -6) }
                    if x.tree != nil { TreeText(x: x) }
                    ScrollView { MarkdownView(last, cwd: x.cwd).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { h = $0 } }
                }.padding(.horizontal, 14).padding(.vertical, 10).frame(width: s.w.map { $0 - 344 } ?? (s.big ? 640 : 360)).background(GridBG())
                VLine(); VStack(spacing: 0) { Prompter(s: s, x: x, fill: true) { need = $0 }; HLine(); AutoButton(s: s, id: x.id, boxed: true); TermButton(ts: ts, cwd: x.cwd) }.frame(width: 250)
            }.frame(height: s.h != nil ? nil : min(s.big ? s.tall(minus: term + 40) : 240, max(104, need + 59, h + (x.tree == nil ? 42 : 64)))).frame(minHeight: s.h == nil ? nil : max(104, need + 59)); TermPane(s, x.cwd, width: s.w ?? (s.big ? 984 : 704), height: termHigh) }.font(ui(13)) }
        }
    }
    func link(_ t: String, _ c: Color = .dim, _ f: @escaping () -> Void) -> some View { Hover(act: f) { Text(t).foregroundStyle(c).fixedSize() } }
}
/// Sol: pasar a claro. Luna: pasar a oscuro.
struct ThemeButton: View {
    @ObservedObject var s: Store
    var body: some View { IconButton(icon: s.light ? "moon" : "sun.max", name: s.light ? T("Modo oscuro") : T("Modo claro"), size: 12) { s.light.toggle() } }
}
extension Session {
    var treeHelp: String { tree == nil ? "" : "Worktree: \(tree!)" + (branch.map { "\n" + T("Rama: %@", $0) } ?? "") + "\n" + (dir.isEmpty ? cwd : dir) }
}
/// Worktree y rama en los que trabaja la sesión.
struct TreeText: View {
    let x: Session
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "arrow.triangle.branch").font(.system(size: 10)).foregroundStyle(Color.accent)
            Text(x.tree ?? "").foregroundStyle(Color.fg).lineLimit(1).truncationMode(.middle)
            if let b = x.branch, b != x.tree { Text(b).foregroundStyle(Color.dim).lineLimit(1).truncationMode(.middle) }
        }.font(ui(12)).help(x.treeHelp).accessibilityElement(children: .ignore).accessibilityLabel(x.treeHelp)
    }
}
struct Tree: View {
    let x: Session
    var body: some View { if x.tree != nil { TreeText(x: x).padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 27, alignment: .leading); HLine() } }
}
struct Facts: View {
    let f: [(String, String)], live: Int?   // `live`: la casilla que se anima
    init(_ f: [(String, String)], live: Int? = nil) { self.f = f; self.live = live }
    var body: some View {
        HStack(spacing: 0) { ForEach(0..<f.count, id: \.self) { i in
            if i > 0 { VLine() }
            VStack(alignment: .leading, spacing: 2) { Text(f[i].0).font(ui(11)).foregroundStyle(Color.dim); Group { if i == live { Working(f[i].1) } else { Text(f[i].1).foregroundStyle(Color.strong) } }.lineLimit(1) }.padding(.horizontal, 12).frame(maxWidth: .infinity, alignment: .leading)
        } }.frame(height: 48)
    }
}

struct Card: View {
    @ObservedObject var s: Store; let r: Request, x: Session
    @State private var armed = false          // evita aprobar con un clic que ya iba en camino
    @State private var draft: String?        // plan que se está editando
    @State private var asking = false        // escribiendo qué cambiar del plan
    @FocusState private var typing: Bool
    @State private var need: CGFloat = 0     // alto de lo que se está escribiendo
    @State private var real: CGFloat = 0     // alto medido del texto; 0 hasta el primer dibujo
    @State private var seen: CGFloat = 0     // alto de la zona en la que se ve, en vertical
    var title: String { [T("Permiso"), T("Pregunta"), T("Plan")][r.kind == .permission ? 0 : r.kind == .question ? 1 : 2] }
    var qi: Int { s.answers[r.id]?.at ?? 0 }
    var picks: Set<String> { s.answers[r.id]?.picks[qi] ?? [] }
    var q: Question? { r.kind == .question ? r.questions[qi] : nil }
    var several: Bool { r.kind == .question && r.questions.count > 1 }   // el número va entre flechas
    var count: String { several ? "" : "1/\(s.requests.count)" }
    static let cap = 20_000   // dibujar textos enormes bloquearía el panel
    let full: Int, text0: String
    init(s: Store, r: Request, x: Session) {
        self.s = s; self.r = r; self.x = x; _draft = State(initialValue: s.drafts[r.id])
        let b = r.body; full = b.utf8.count; text0 = full > Self.cap ? String(b.prefix(Self.cap)) + "\n…" : b
    }
    var text: String { q?.text ?? text0 }
    var cols: Int { s.w == nil ? (s.big ? 84 : 41) : Int((column - 28) / 7.4) }
    /// Ancho del texto. En horizontal, lo que dejan el título y los botones.
    var column: CGFloat {
        guard let w = s.w else { return s.big ? 640 : s.vertical ? 340 : 330 }
        return s.vertical ? w : max(240, w - 93 - (q.map { CGFloat($0.options.count + 1) * 119 - 1 } ?? (r.kind == .plan ? 236 : 212)))
    }
    var room: CGFloat { !s.vertical && s.h != nil ? s.h! : s.big ? s.tall(minus: s.vertical ? 200 : 40) : s.vertical ? 300 : 200 }
    /// Líneas que ocupa en pantalla, para avisar si no caben todas.
    var lines: Int { text.split(separator: "\n", omittingEmptySubsequences: false).reduce(0) { $0 + max(1, ($1.count + cols - 1) / cols) } }
    /// Tarjeta horizontal: lo que ocupa el texto, hasta el máximo.
    var high: CGFloat { draft != nil ? room : min(room, max(need == 0 ? 0 : need + (q?.multi == true || asking ? 35 : 0), r.kind == .question ? 92 : 104, (real > 0 ? real : CGFloat(lines) * 19.5) + 44)) }
    var more: String? { if full > Self.cap { return T("Recortado: ve allí para leerlo entero") }; return draft == nil && (s.vertical && s.h != nil ? seen > 0 && real + 28 > seen + 1 : real > room - (s.vertical ? 27 : 43)) ? T("Hay más: desplaza para verlo todo") : nil }

    var body: some View {
        Group { if s.vertical { tall } else { wide } }.font(ui(13)).allowsHitTesting(armed)
            .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { armed = true } }
    }
    /// Los planes y preguntas se dibujan; lo que se va a ejecutar se enseña literal.
    @ViewBuilder var message: some View {
        if draft != nil {
            TextEditor(text: Binding(get: { draft ?? "" }, set: { draft = $0; s.drafts[r.id] = $0 })).font(mono(12)).foregroundStyle(Color.strong).tint(.accent).lineSpacing(3)
                .scrollContentBackground(.hidden).focused($typing).accessibilityLabel(T("Texto del plan"))
                .onAppear { s.panel?.makeKey(); DispatchQueue.main.async { typing = true } }
        }
        else if r.kind == .permission { Text(text).font(mono(12)).foregroundStyle(Color.strong).lineSpacing(4).textSelection(.enabled) }
        else { MarkdownView(text, size: 13, cwd: x.cwd).foregroundStyle(Color.strong) }
    }
    var tall: some View {
        Cap(max: s.h, fill: draft != nil) { VStack(spacing: 0) {
            HStack(spacing: 0) { Button { s.mode = .min } label: { HStack { Text(title); Spacer(); Text(count) }.fontWeight(.semibold).foregroundStyle(Color.onAcid).padding(.horizontal, 12).frame(height: 30).contentShape(Rectangle()) }.buttonStyle(.plain).help(T("Minimizar sin responder")); if several { Steps(s: s, r: r, at: qi) }; SizeButton(s: s, tint: .onAcid).padding(.trailing, 6) }.background(Color.acid)
            Facts([(T("agente"), x.agent.label), (T("repo"), x.repo), (T("sesión"), x.title)]); HLine(); Tree(x: x)
            if draft != nil { message.padding(8).frame(height: s.h == nil ? room : nil).frame(minHeight: s.h == nil ? nil : 100) } else { Fit(max: room, flex: s.h != nil) { message.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { real = $0 }.padding(.horizontal, 12).padding(.vertical, 14) }.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { seen = $0 }.background(GridBG()) }
            HLine()
            if let more { Text(more).foregroundStyle(Color.accent).frame(height: 26); HLine() }
            if let q {
                VStack(spacing: 0) {
                    ForEach(Array(q.options.enumerated()), id: \.offset) { i, o in option(i, o, q).frame(minHeight: 35); HLine() }
                    if q.multi { Btn(T("Enviar"), accent: true) { submit(q) }.frame(height: 35); HLine() }
                    Field(placeholder: T("Otra respuesta"), focus: false, fill: false, keep: (s, s.field(r, qi))) { s.answer(r, $0, picked: false) }
                }
            } else if r.kind == .plan { planActions } else { HStack(spacing: 0) { actions }.frame(height: 36); if r.automatic { HLine(); AutoButton(s: s, id: r.session).frame(height: 32) } }
        }.frame(width: column) }
    }
    var wide: some View {
        HStack(spacing: 0) {
            Button { s.mode = .min } label: {
                VStack(alignment: .leading) { Text(title); Spacer(); if !several { Text(count) }; Clock(since: r.at) }.fontWeight(.semibold).foregroundStyle(Color.onAcid)
                    .padding(.horizontal, 12).padding(.vertical, 10).frame(width: 92, alignment: .leading).background(Color.acid).contentShape(Rectangle())
            }.buttonStyle(.plain).help(T("Minimizar sin responder")).overlay(alignment: .leading) { if several { Steps(s: s, r: r, at: qi).padding(.leading, 5) } }
            VStack(alignment: .leading, spacing: 6) {
                if draft != nil { message.padding(.leading, -5) } else { ScrollView { message.frame(maxWidth: .infinity, alignment: .leading).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { real = $0 } } }
                HStack { Text(more ?? "\(x.agent.label) / \(x.repo)\(x.tree.map { " / " + $0 } ?? "") / \(x.title)").foregroundStyle(more == nil ? Color.dim : .accent).lineLimit(1); Spacer(minLength: 0); SizeButton(s: s).padding(.vertical, -4).padding(.trailing, -6) }
            }.padding(.horizontal, 14).padding(.vertical, 10).frame(width: column).background(GridBG())
            VLine()
            if let q {
                ForEach(Array(q.options.enumerated()), id: \.offset) { i, o in option(i, o, q).frame(width: 118); VLine() }
                VStack(spacing: 0) { Field(placeholder: T("Otra"), focus: false, fill: false, keep: (s, s.field(r, qi)), grow: { need = $0 }) { s.answer(r, $0, picked: false) }; if q.multi { Spacer(minLength: 0); HLine(); Btn(T("Enviar"), accent: true) { submit(q) }.frame(height: 34) } }.frame(width: 118)
            } else if r.kind == .plan { planActions.frame(width: 236)
            } else {
                VStack(spacing: 0) {
                    HStack(spacing: 0) { yes; if r.alwaysRule != nil { VLine(); always } }; HLine(); HStack(spacing: 0) { no; VLine(); there }
                    if r.automatic { HLine(); AutoButton(s: s, id: r.session) }
                }.frame(width: 212)
            }
        }.frame(height: high)
    }
    /// Aprobar, editar el texto, o devolverlo con un comentario.
    @ViewBuilder var planActions: some View {
        let h: CGFloat? = s.vertical ? 35 : nil
        if let d = draft {
            let l = s.vertical ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
            l {
                Btn(T("Aprobar mi versión"), accent: true) { if !d.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { s.resolve(r, r.approve(plan: d)) } }
                if s.vertical { VLine() } else { HLine() }
                Btn(T("Descartar cambios")) { draft = nil; s.drafts[r.id] = nil }
            }.frame(height: h)
        } else if asking {
            VStack(spacing: 0) {
                Field(placeholder: T("Qué hay que cambiar"), focus: true, fill: !s.vertical, keep: (s, r.id.uuidString), grow: { need = $0 }) { s.resolve(r, r.revise($0)) }
                HLine(); Btn(T("Cancelar")) { asking = false }.frame(height: 32)
            }
        } else {
            VStack(spacing: 0) {
                HStack(spacing: 0) { yes; VLine(); Btn(T("Editar")) { draft = r.body } }.frame(height: h); HLine()
                HStack(spacing: 0) { Btn(T("Pedir cambios")) { asking = true; s.panel?.makeKey() }; VLine(); no }.frame(height: h); HLine()
                there.frame(height: h)
            }
        }
    }
    var yes: some View { Btn(r.kind == .plan ? T("Aprobar") : T("Permitir"), accent: true) { s.resolve(r, r.allow()) } }
    var no: some View { Btn(r.kind == .plan ? T("Rechazar") : T("Denegar")) { s.resolve(r, r.deny()) } }
    var always: some View { Btn(T("Siempre")) { s.resolve(r, r.allow(always: true)) }.help(T("Permitir siempre: %@", r.alwaysRule ?? "")) }
    var there: some View { Btn(T("Ir allí")) { s.answerThere(r) } }
    @ViewBuilder var actions: some View { yes; VLine(); if r.alwaysRule != nil { always; VLine() }; no; VLine(); there }

    func option(_ i: Int, _ o: String, _ q: Question) -> some View {
        let on = q.multi ? picks.contains(o) : s.answers[r.id]?.given[qi] == o
        let l = s.vertical ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
        return Hover { if q.multi { s.tick(r, o) } else { s.answer(r, o, picked: true) } } c: {
            l { Text(on ? "■" : q.multi ? "□" : "\(i + 1)").foregroundStyle(Color.accent); if !s.vertical { Spacer(minLength: 0) }; Text(o).lineLimit(3).help(o) }
                .padding(.horizontal, 12).padding(.vertical, s.vertical ? 8 : 10).frame(maxWidth: .infinity, maxHeight: s.vertical ? nil : .infinity, alignment: .leading)
        }
    }
    func submit(_ q: Question) { if !picks.isEmpty { s.answer(r, q.options.filter(picks.contains).joined(separator: ", "), picked: true) } }
}
/// ‹ 2/3 ›: pasar de una pregunta a otra sin contestar.
struct Steps: View {
    @ObservedObject var s: Store; let r: Request, at: Int
    var body: some View {
        let n = r.questions.count
        HStack(spacing: 0) {
            arrow("chevron.left", T("Pregunta anterior"), -1, at > 0)
            Text("\(at + 1)/\(n)").fontWeight(.semibold).monospacedDigit().foregroundStyle(Color.onAcid).fixedSize()
            arrow("chevron.right", T("Pregunta siguiente"), 1, at + 1 < n)
        }
    }
    func arrow(_ icon: String, _ name: String, _ d: Int, _ on: Bool) -> some View {
        Button { s.move(r, d) } label: {
            Image(systemName: icon).font(.system(size: 11, weight: .bold)).foregroundStyle(Color.onAcid).opacity(on ? 1 : 0.3).frame(width: 24, height: 26).contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(!on).help(name).accessibilityLabel(name)
    }
}
