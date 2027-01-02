import SwiftUI
import SwiftTerm

/// Ventana siempre visible que no activa la app ni roba el foco.
final class PingPanel: NSPanel {
    let store: Store
    private var size = CGSize(width: 112, height: 28)
    /// Esquina fija: el panel crece desde ella hacia el centro de la pantalla.
    private var anchor = CGPoint.zero, right = true, top = true
    private var press: NSPoint?, origin = NSPoint.zero, dragging = false
    /// Cambio de tamaño en marcha: qué borde, cómo estaba todo al empezar y el clic retenido por si no hay arrastre.
    private var sizing: (grip: Grip, frame: NSRect, size: CGSize, pill: Double, mode: Store.Mode, vertical: Bool, right: Bool, top: Bool)?
    private var held: (event: NSEvent, grip: Grip)?
    var pointer: () -> NSPoint = { NSEvent.mouseLocation }   // las pruebas ponen el suyo
    var offscreen = false

    init(_ s: Store) {
        store = s
        super.init(contentRect: .init(x: 0, y: 0, width: 112, height: 28), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .statusBar; collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false; backgroundColor = .clear; hasShadow = true; hidesOnDeactivate = false; becomesKeyOnlyIfNeeded = true; animationBehavior = .none
        let d = UserDefaults.standard
        if let a = d.array(forKey: "anchor") as? [Double], a.count == 4 { anchor = .init(x: a[0], y: a[1]); right = a[2] > 0; top = a[3] > 0 }
        else if let v = NSScreen.main?.visibleFrame { anchor = .init(x: v.maxX - 24, y: v.maxY - 24) }
        appearance = NSAppearance(named: .darkAqua)
        ignoresMouseEvents = testing   // un clic real no debe alterar las pruebas
        host()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.store.objectWillChange.send(); self?.place(false) }
    }
    override var canBecomeKey: Bool { !offscreen && !testing }   // las pruebas nunca cogen el teclado
    private let testing = ProcessInfo.processInfo.environment["PING_TEST"] == "1"
    override var canBecomeMain: Bool { false }

    private func host() {
        let c = Alignment(horizontal: right ? .trailing : .leading, vertical: top ? .top : .bottom)
        let root = Root(s: store, corner: c) { [weak self] z in self?.fit(z) }
        if let h = contentView as? NSHostingView<Root> { h.rootView = root; return }
        let h = First(rootView: root); h.sizingOptions = []; h.wantsLayer = true; h.layer?.cornerRadius = 2; h.layer?.masksToBounds = true
        contentView = h
        h.addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    private func fit(_ z: CGSize) { guard z.width > 1, z != size else { return }; size = z; place(sizing == nil) }

    private var area: NSRect {
        (NSScreen.screens.first { $0.frame.insetBy(dx: -2, dy: -2).contains(anchor) } ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? .zero
    }
    func place(_ animate: Bool) {
        var o = CGPoint(x: right ? anchor.x - size.width : anchor.x, y: top ? anchor.y - size.height : anchor.y)
        if offscreen { o = .init(x: -20000, y: 0) } else {
            let v = area
            o.x = max(v.minX, min(o.x, v.maxX - size.width)); o.y = max(v.minY, min(o.y, v.maxY - size.height))
        }
        let f = NSRect(origin: o, size: size)
        if animate, isVisible, !offscreen, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            NSAnimationContext.runAnimationGroup({ c in
                c.duration = 0.18; c.timingFunction = .init(controlPoints: 0.2, 0.8, 0.2, 1); animator().setFrame(f, display: true)
            }, completionHandler: { [weak self] in self?.invalidateShadow() })
        } else { setFrame(f, display: true); invalidateShadow() }
    }

    // MARK: arrastre desde cualquier punto, sin interferir con los clics

    override func sendEvent(_ e: NSEvent) {
        switch e.type {
        case .leftMouseDown:
            store.voice.click()
            if let g = grip(at: e.locationInWindow) { held = (e, g); press = pointer(); dragging = false; return }
            down(e)
        case .leftMouseDragged:
            guard let p = press else { break }
            let m = pointer(), dx = m.x - p.x, dy = m.y - p.y
            if !dragging {
                if hypot(dx, dy) < 4 { return }
                dragging = true
                if let g = held?.grip { begin(g) }
                // Cancela el botón que quedó pulsado soltándolo fuera.
                else if let up = NSEvent.mouseEvent(with: .leftMouseUp, location: .init(x: -9999, y: -9999), modifierFlags: [], timestamp: e.timestamp, windowNumber: windowNumber, context: nil, eventNumber: e.eventNumber, clickCount: 1, pressure: 0) { super.sendEvent(up) }
            }
            if held != nil { resize(dx, dy) } else { setFrameOrigin(.init(x: origin.x + dx, y: origin.y + dy)) }
            return
        case .leftMouseUp:
            press = nil
            if let h = held {
                held = nil
                if dragging { dragging = false; DispatchQueue.main.async { self.finish() } }   // tras el último dibujo
                else { NSApp.postEvent(e, atStart: true); down(h.event); super.sendEvent(h.event) }   // era un clic normal
                return
            }
            if dragging { dragging = false; dropped(); return }
        case .keyDown: if e.keyCode == 53, store.voice.escape() { return }; if newline(e) { return }
        default: break
        }
        super.sendEvent(e)
    }
    private func down(_ e: NSEvent) {
        let hit = contentView?.hitTest(e.locationInWindow)
        var up = hit; while let v = up, !(v is TerminalView) { up = v.superview }
        if let t = up { makeKey(); makeFirstResponder(t) }   // en la terminal, arrastrar selecciona
        press = hit is NSText || hit is NSTextField || up != nil ? nil : pointer()
        origin = frame.origin; dragging = false
    }

    // MARK: tamaño, arrastrando un borde o una esquina

    /// Qué se agarra en ese punto. La pastilla, solo por las esquinas: el resto la mueve.
    func grip(at p: NSPoint) -> Grip? {
        let z = frame.size, mini = store.mode == .min, tall = mini || store.stretches
        guard NSRect(origin: .zero, size: z).contains(p) else { return nil }
        func side(_ v: CGFloat, _ end: CGFloat, _ d: CGFloat) -> Int { v < d ? -1 : end - v < d ? 1 : 0 }
        let k: CGFloat = mini ? 9 : 12, c = Grip(x: side(p.x, z.width, k), y: side(p.y, z.height, k))
        if tall, c.x != 0, c.y != 0 { return c }
        if mini { return nil }
        let e = Grip(x: side(p.x, z.width, 5), y: tall ? side(p.y, z.height, 5) : 0)
        return e == Grip() ? nil : e
    }
    private func corner() { anchor = .init(x: right ? frame.maxX : frame.minX, y: top ? frame.maxY : frame.minY) }
    /// El lado contrario al que se agarra se queda quieto.
    private func begin(_ g: Grip) {
        sizing = (g, frame, store.size, store.pill, store.mode, store.vertical, right, top)
        if g.x != 0 { right = g.x < 0 }; if g.y != 0 { top = g.y < 0 }
        corner(); host()
    }
    private func resize(_ dx: CGFloat, _ dy: CGFloat) {
        guard let s = sizing, s.mode == store.mode, s.vertical == store.vertical else { return }   // ha salido otra cosa a medio arrastrar
        let w = s.frame.width + dx * CGFloat(s.grip.x), h = s.frame.height + dy * CGFloat(s.grip.y), v = area
        if s.mode == .min {
            let a = s.frame.width, b = s.frame.height, k = s.pill * (w * a + h * b) / (a * a + b * b)
            store.pill = min(max((k * 50).rounded() / 50, Store.pills.lowerBound), Store.pills.upperBound); return
        }
        var z = store.size; let l = store.least
        if s.grip.x != 0 { z.width = max(l.width, min(w, right ? anchor.x - v.minX : v.maxX - anchor.x)).rounded() }
        if s.grip.y != 0 { z.height = max(l.height, min(h, top ? anchor.y - v.minY : v.maxY - anchor.y)).rounded() }
        if z != store.size { store.size = z }
    }
    private func finish() {
        guard let s = sizing else { return }
        sizing = nil
        if s.mode == store.mode, s.vertical == store.vertical, s.mode != .min {
            // Lo que el contenido no ha seguido no se guarda: cambiaría las demás pantallas sin que se viera aquí.
            func real(_ asked: CGFloat, _ got: CGFloat, _ start: CGFloat, _ old: CGFloat) -> CGFloat {
                abs(got - asked) <= 1 ? asked : abs(got - start) <= 1 ? old : got < asked ? max(got, old) : got
            }
            var z = store.size
            if s.grip.x != 0 { z.width = real(z.width, frame.width, s.frame.width, s.size.width) }
            if s.grip.y != 0 { z.height = real(z.height, frame.height, s.frame.height, s.size.height) }
            if z != store.size { store.size = z }
        }
        right = s.right; top = s.top; corner(); save()
    }
    override func mouseMoved(with e: NSEvent) { point(e.locationInWindow) }
    override func mouseEntered(with e: NSEvent) { point(e.locationInWindow) }
    override func mouseExited(with e: NSEvent) { point(nil) }
    private func point(_ p: NSPoint?) {
        guard sizing == nil, held == nil else { return }
        let g = p.flatMap(grip(at:))
        if let g { Self.cursor(g).set() } else if store.grip != nil { NSCursor.arrow.set() }
        if store.grip != g { store.grip = g }
    }
    private static func cursor(_ g: Grip) -> NSCursor {
        _ = background
        if #available(macOS 15, *) {
            let p: NSCursor.FrameResizePosition = switch (g.x, g.y) { case (-1, 1): .topLeft; case (1, 1): .topRight; case (-1, -1): .bottomLeft; case (1, -1): .bottomRight; case (-1, _): .left; case (1, _): .right; case (_, 1): .top; default: .bottom }
            return .frameResize(position: p, directions: .all)
        }
        return g.x != 0 ? .resizeLeftRight : .resizeUpDown
    }
    /// Ping casi nunca es la app activa, y macOS ignora el cursor de las demás si no se le pide esto.
    private static let background: Void = {
        typealias Main = @convention(c) () -> Int32
        typealias Put = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32
        let all = UnsafeMutableRawPointer(bitPattern: -2)
        guard let m = dlsym(all, "CGSMainConnectionID"), let p = dlsym(all, "CGSSetConnectionProperty") else { return }
        let id = unsafeBitCast(m, to: Main.self)()
        _ = unsafeBitCast(p, to: Put.self)(id, id, "SetsCursorInBackground" as CFString, kCFBooleanTrue)
    }()

    /// Mayús+Intro: salto de línea donde está el cursor. Intro solo sigue enviando.
    private func newline(_ e: NSEvent) -> Bool {
        guard e.keyCode == 36 || e.keyCode == 76, e.modifierFlags.intersection([.shift, .control, .option, .command]) == .shift,
              let t = firstResponder as? NSTextView, !t.hasMarkedText() else { return false }
        t.insertNewlineIgnoringFieldEditor(nil); t.scrollRangeToVisible(t.selectedRange()); return true
    }
    /// Copiar y pegar funcionan aunque Ping no sea la app activa.
    override func performKeyEquivalent(with e: NSEvent) -> Bool {
        if super.performKeyEquivalent(with: e) { return true }
        let mods = e.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting(.capsLock)
        if e.charactersIgnoringModifiers?.lowercased() == "z", let u = (firstResponder as? NSTextView)?.undoManager {
            if mods == .command, u.canUndo { u.undo(); return true }
            if mods == [.command, .shift], u.canRedo { u.redo(); return true }
        }
        guard mods == .command,
              let a: Selector = ["c": #selector(NSText.copy(_:)), "v": #selector(NSText.paste(_:)), "x": #selector(NSText.cut(_:)), "a": #selector(NSText.selectAll(_:))][e.charactersIgnoringModifiers ?? ""] else { return false }
        return NSApp.sendAction(a, to: nil, from: self)
    }
    func dropped() {
        let v = (NSScreen.screens.first { $0.frame.contains(CGPoint(x: frame.midX, y: frame.midY)) } ?? NSScreen.main)?.visibleFrame ?? area
        right = frame.midX > v.midX; top = frame.midY > v.midY
        anchor = .init(x: min(max(right ? frame.maxX : frame.minX, v.minX), v.maxX), y: min(max(top ? frame.maxY : frame.minY, v.minY), v.maxY))
        if store.mode == .min {   // junto a un borde se orienta solo
            let l = abs(frame.minX - v.minX), r = abs(v.maxX - frame.maxX), t = abs(v.maxY - frame.maxY), b = abs(frame.minY - v.minY)
            let out = (l: frame.minX < v.minX, r: frame.maxX > v.maxX, t: frame.maxY > v.maxY, b: frame.minY < v.minY)
            let dx = min(out.l ? 0 : l, out.r ? 0 : r), dy = min(out.t ? 0 : t, out.b ? 0 : b)
            if min(dx, dy) <= 16 {
                store.vertical = dx <= dy
                if dx <= dy { anchor.x = right ? v.maxX - 6 : v.minX + 6 } else { anchor.y = top ? v.maxY - 6 : v.minY + 6 }
            }
        }
        save()
    }
    private func save() {
        UserDefaults.standard.set([anchor.x, anchor.y, right ? 1 : 0, top ? 1 : 0], forKey: "anchor")
        host(); place(true)
    }
}
/// Acepta el primer clic aunque otra app esté activa.
final class First<V: View>: NSHostingView<V> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
