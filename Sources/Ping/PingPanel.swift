import SwiftUI
import SwiftTerm

/// Ventana siempre visible que no activa la app ni roba el foco.
final class PingPanel: NSPanel {
    let store: Store
    private var size = CGSize(width: 112, height: 28)
    /// Esquina fija: el panel crece desde ella hacia el centro de la pantalla.
    private var anchor = CGPoint.zero, right = true, top = true
    private var press: NSPoint?, origin = NSPoint.zero, dragging = false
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
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.place(false) }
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
    }
    private func fit(_ z: CGSize) { guard z.width > 1, z != size else { return }; size = z; place(true) }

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
            let hit = contentView?.hitTest(e.locationInWindow)
            var up = hit; while let v = up, !(v is TerminalView) { up = v.superview }
            if let t = up { makeKey(); makeFirstResponder(t) }   // en la terminal, arrastrar selecciona
            press = hit is NSText || hit is NSTextField || up != nil ? nil : NSEvent.mouseLocation
            origin = frame.origin; dragging = false
        case .leftMouseDragged:
            guard let p = press else { break }
            let m = NSEvent.mouseLocation, dx = m.x - p.x, dy = m.y - p.y
            if !dragging {
                if hypot(dx, dy) < 4 { return }
                dragging = true
                // Cancela el botón que quedó pulsado soltándolo fuera.
                if let up = NSEvent.mouseEvent(with: .leftMouseUp, location: .init(x: -9999, y: -9999), modifierFlags: [], timestamp: e.timestamp, windowNumber: windowNumber, context: nil, eventNumber: e.eventNumber, clickCount: 1, pressure: 0) { super.sendEvent(up) }
            }
            setFrameOrigin(.init(x: origin.x + dx, y: origin.y + dy)); return
        case .leftMouseUp:
            press = nil
            if dragging { dragging = false; dropped(); return }
        case .keyDown: if e.keyCode == 53, store.voice.escape() { return }; if newline(e) { return }
        default: break
        }
        super.sendEvent(e)
    }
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
        UserDefaults.standard.set([anchor.x, anchor.y, right ? 1 : 0, top ? 1 : 0], forKey: "anchor")
        host(); place(true)
    }
}
/// Acepta el primer clic aunque otra app esté activa.
final class First<V: View>: NSHostingView<V> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
