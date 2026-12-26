import SwiftUI

/// Los dos colores que elige el usuario. Los demás tonos salen de ellos.
struct Pair: Equatable, Hashable {
    var bg: UInt32, accent: UInt32
    init(_ bg: UInt32, _ accent: UInt32) { self.bg = bg; self.accent = accent }
    /// «070807/C8FF2E»: así se guarda.
    init?(_ s: String) {
        let p = s.split(separator: "/").compactMap { $0.count == 6 ? UInt32($0, radix: 16) : nil }
        guard p.count == 2 else { return nil }; self.init(p[0], p[1])
    }
    var text: String { String(format: "%06X/%06X", bg, accent) }
    static func original(light: Bool) -> Pair { light ? Pair(0xFFFFFF, 0x1A9CFF) : Pair(0x070807, 0xC8FF2E) }
    /// Combinaciones listas para usar; la primera es la original.
    static func presets(light: Bool) -> [(name: String, pair: Pair)] {
        light ? [(T("Cielo"), original(light: true)), (T("Ámbar"), Pair(0xFBF6EA, 0xD9660A)), (T("Bosque"), Pair(0xF2F8F3, 0x1B8A4B)), (T("Coral"), Pair(0xFFF5F3, 0xE0483A)), (T("Violeta"), Pair(0xF7F4FD, 0x7A4DE0))]
            : [(T("Ácido"), original(light: false)), (T("Ámbar"), Pair(0x0F0B05, 0xFFB02E)), (T("Hielo"), Pair(0x07101A, 0x5CD6FF)), (T("Coral"), Pair(0x140A0A, 0xFF6B5E)), (T("Violeta"), Pair(0x0E0A16, 0xB794FF))]
    }
}

/// `acid` es para rellenos y `accent` para letras y líneas; `onAcid` y `onAccent`, el texto que va encima de cada uno.
enum Tone: Int, CaseIterable { case bg, fg, strong, dim, hair, off, hov, acid, accent, acidDim, corner, busy, head, grid, code, quote, inverse, onAcid, onAccent }

enum Theme {
    static var isLight = false   // el modo del panel; lo pone Store
    static var dark = stored(light: false) { didSet { colors = build() } }
    static var light = stored(light: true) { didSet { colors = build() } }
    /// Se calculan una vez por cambio: las barras de estado se redibujan varias veces por segundo.
    private static var colors = build()
    static func color(_ t: Tone) -> Color { colors[t.rawValue] }

    static func key(light: Bool) -> String { light ? "lightPair" : "darkPair" }
    /// `--pair fondo/acento` prueba una combinación en las capturas sin guardarla.
    private static func stored(light: Bool) -> Pair {
        let a = CommandLine.arguments
        if a.contains("--shots"), let i = a.firstIndex(of: "--pair"), i + 1 < a.count, let p = Pair(a[i + 1]) { return p }
        return (Lang.testing ? nil : UserDefaults.standard.string(forKey: key(light: light)).flatMap(Pair.init)) ?? .original(light: light)
    }
    private static func build() -> [Color] {
        let d = shades(dark, light: false), l = shades(light, light: true)
        return Tone.allCases.map { Color(d[$0.rawValue], light: l[$0.rawValue]) }
    }

    /// Los tonos de una combinación, en el orden de `Tone`. Las originales conservan los suyos, elegidos a mano.
    static func shades(_ p: Pair, light: Bool) -> [UInt32] {
        if p == .original(light: light) {
            return light
                ? [0xFFFFFF, 0x14181C, 0x000000, 0x5C6873, 0xCFD8DF, 0xDDE5EB, 0xE6F2FF, 0x1A9CFF, 0x0055FF, 0xA6D4FF, 0x0055FF, 0x4E5D69, 0xF3F7FA, 0xF1F5F8, 0xF3F7FA, 0x46525D, 0xFFFFFF, 0, 0]
                : [0x070807, 0xD9DDD4, 0xFFFFFF, 0x878D80, 0x30332D, 0x282B25, 0x12140F, 0xC8FF2E, 0xC8FF2E, 0x5D7717, 0xD9DDD4, 0xAAB39D, 0x10120E, 0x131512, 0x151813, 0xA6AC9F, 0x000000, 0, 0]
        }
        let strong = ink(p.bg), fg = legible(mix(p.bg, strong, 0.88), on: p.bg)
        func m(_ k: Double) -> UInt32 { mix(p.bg, fg, k) }
        let acid = legible(p.accent, on: p.bg, 1.5), accent = legible(p.accent, on: p.bg)
        return Tone.allCases.map { t in
            switch t {
            case .bg, .inverse: p.bg
            case .fg: fg
            case .strong: strong
            case .dim: legible(m(0.62), on: p.bg)
            case .quote: legible(m(0.78), on: p.bg)
            case .busy: legible(m(0.75), on: p.bg, 3)
            case .hair: m(0.19)
            case .off: m(0.14)
            case .code: m(0.06)
            case .hov: m(0.06)
            case .grid: m(0.05)
            case .head: m(0.04)
            case .acid: acid
            case .accent: accent
            case .acidDim: mix(p.bg, acid, 0.45)
            case .corner: light ? accent : fg
            case .onAcid: ink(acid)
            case .onAccent: ink(accent)
            }
        }
    }

    /// Los 16 colores de la terminal: claros u oscuros según el fondo elegido, no según el modo.
    static func ansi(light: Bool) -> [UInt32] {
        let p = light ? Theme.light : dark, pale = ink(p.bg) == 0
        let c: [UInt32] = pale
            ? [0x14181C, 0xB3261E, 0x1B7A3D, 0x8A5A00, 0x0057B8, 0x8E2F9E, 0x00707A, 0x5C6873, 0x46525D, 0xD0362C, 0x23934B, 0xA06A00, 0x0072D6, 0xA63DB8, 0x00858F, 0x2B333A]
            : [0x1C1F1A, 0xF2665B, 0x8BD450, 0xE0C04A, 0x6BA8F5, 0xD08BE8, 0x5CCFD6, 0xD9DDD4, 0x878D80, 0xFF8A80, 0xB0F070, 0xF5DA6A, 0x94C2FF, 0xE3AEF5, 0x8AE8ED, 0xFFFFFF]
        // El negro sobre fondo oscuro se deja como está: ha de confundirse con él.
        return p == .original(light: light) ? c : c.enumerated().map { !pale && $0.offset == 0 ? $0.element : legible($0.element, on: p.bg) }
    }

    // MARK: cuentas con colores

    static func mix(_ a: UInt32, _ b: UInt32, _ k: Double) -> UInt32 {
        [16, 8, 0].reduce(0) { r, s in
            let x = Double(a >> s & 255), y = Double(b >> s & 255); return r | UInt32((x + (y - x) * k).rounded()) << s
        }
    }
    /// Contraste entre dos colores según WCAG: de 1 a 21.
    static func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        func l(_ h: UInt32) -> Double {
            func c(_ s: UInt32) -> Double { let v = Double(h >> s & 255) / 255; return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
            return 0.2126 * c(16) + 0.7152 * c(8) + 0.0722 * c(0)
        }
        let x = l(a), y = l(b); return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }
    /// Negro o blanco, lo que mejor se lea encima. Uno de los dos llega siempre a 4,5.
    static func ink(_ c: UInt32) -> UInt32 { contrast(0, c) >= contrast(0xFFFFFF, c) ? 0 : 0xFFFFFF }
    /// El mismo color, acercado al blanco o al negro solo lo necesario para distinguirse del fondo.
    static func legible(_ c: UInt32, on bg: UInt32, _ least: Double = 4.5) -> UInt32 {
        let to = ink(bg)
        return stride(from: 0, through: 1, by: 0.04).lazy.map { mix(c, to, $0) }.first { contrast($0, bg) >= least } ?? to
    }
}

/// El selector de color de macOS. Vive fuera de las vistas porque el panel se redibuja entero con cada cambio.
@MainActor final class Picker: NSObject {
    static let shared = Picker()
    private weak var store: Store?
    private var part: WritableKeyPath<Pair, UInt32> = \.bg

    func open(_ s: Store, _ part: WritableKeyPath<Pair, UInt32>) {
        let p = NSColorPanel.shared
        p.setTarget(nil); p.setAction(nil)   // poner el color inicial no debe contar como un cambio
        store = s; self.part = part
        p.showsAlpha = false; p.isContinuous = true; p.hidesOnDeactivate = false; p.level = .popUpMenu
        p.title = part == \.bg ? T("Fondo") : T("Acento"); p.color = NSColor(Color(s.pair[keyPath: part]))
        p.setTarget(self); p.setAction(#selector(pick(_:)))
        NSApp.activate(); p.makeKeyAndOrderFront(nil)
    }
    @objc private func pick(_ p: NSColorPanel) {
        guard p.isVisible, let s = store, let c = p.color.usingColorSpace(.sRGB) else { return }
        let h = [c.redComponent, c.greenComponent, c.blueComponent].reduce(UInt32(0)) { $0 << 8 | UInt32((min(max($1, 0), 1) * 255).rounded()) }
        if s.pair[keyPath: part] != h { s.pair[keyPath: part] = h }
    }
    func close() {
        store = nil
        if NSColorPanel.sharedColorPanelExists { NSColorPanel.shared.setTarget(nil); NSColorPanel.shared.orderOut(nil) }
    }
}

/// Muestra de una combinación: mitad fondo, mitad acento.
struct Swatch: View {
    let colors: [UInt32]
    var body: some View {
        HStack(spacing: 0) { ForEach(0..<colors.count, id: \.self) { Color(colors[$0]) } }
            .frame(width: 18, height: 12).overlay(Rectangle().strokeBorder(Color.dim)).accessibilityHidden(true)
    }
}
