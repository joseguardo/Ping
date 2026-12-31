import AppKit
import Carbon.HIToolbox

/// Combinación de teclas. `key` es lo que se enseña: depende del teclado con el que se grabó.
struct Shortcut: Equatable {
    let code: Int, mods: NSEvent.ModifierFlags, key: String
    static let all: NSEvent.ModifierFlags = [.control, .option, .shift, .command]
    static let standard = Shortcut(code: kVK_ANSI_P, mods: [.control, .option], key: "P")
    static let dictate = Shortcut(code: kVK_ANSI_D, mods: [.control, .option], key: "D")
    private static let fkeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20]
    private static let named = [kVK_Space: "␣", kVK_Return: "↩", kVK_ANSI_KeypadEnter: "⌤", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Escape: "⎋", kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓", kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟"]

    init(code: Int, mods: NSEvent.ModifierFlags, key: String) { self.code = code; self.mods = mods.intersection(Self.all); self.key = key }
    init(_ e: NSEvent) {
        let c = Int(e.keyCode), f = Self.fkeys.firstIndex(of: c).map { "F\($0 + 1)" }
        self.init(code: c, mods: e.modifierFlags, key: f ?? Self.named[c] ?? (e.characters(byApplyingModifiers: []) ?? "?").uppercased())
    }
    /// Se guarda como «código:modificadores:tecla».
    init?(_ t: String) {
        let p = t.split(separator: ":", maxSplits: 2).map(String.init)
        guard p.count == 3, let c = Int(p[0]), let m = UInt(p[1]), (0...127).contains(c) else { return nil }
        self.init(code: c, mods: .init(rawValue: m), key: p[2])
        guard valid else { return nil }
    }
    var text: String { "\(code):\(mods.rawValue):\(key)" }
    private var symbols: String { [(NSEvent.ModifierFlags.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")].filter { mods.contains($0.0) }.map(\.1).joined() }
    var name: String { symbols + key }
    /// Funciona en todas las apps: no puede quitarles ⌘C ni lo que se escribe, como ⌥2 o ⇧A.
    var valid: Bool { Self.fkeys.contains(code) || symbols.count > 1 && !mods.isDisjoint(with: [.control, .command]) }
}

/// Registra los atajos en macOS (no necesita permisos) y graba uno nuevo.
@MainActor final class HotKey: ObservableObject {
    enum Action: UInt32, CaseIterable { case toggle = 1, speak
        var standard: Shortcut { self == .toggle ? .standard : .dictate }
        var other: Action { self == .toggle ? .speak : .toggle }
    }
    static let shared = HotKey()
    @Published private(set) var recording: Action?
    @Published private(set) var notes: [Action: String] = [:]
    private weak var store: Store?
    private var refs: [Action: EventHotKeyRef] = [:], monitor: Any?, blur: Any?

    /// Las pruebas y las capturas no llaman aquí: no cogen teclas del usuario.
    func start(_ s: Store) {
        store = s
        let kinds = [kEventHotKeyPressed, kEventHotKeyReleased].map { EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0)) }
        InstallEventHandler(GetApplicationEventTarget(), { _, e, _ in
            var id = EventHotKeyID()
            GetEventParameter(e, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            let down = GetEventKind(e) == UInt32(kEventHotKeyPressed), n = id.id
            MainActor.assumeIsolated { HotKey.shared.fire(n, down) }; return noErr
        }, kinds.count, kinds, nil, nil)
        apply()
    }
    private func fire(_ id: UInt32, _ down: Bool) {
        switch Action(rawValue: id) {
        case .toggle: if down { store?.toggle() }
        case .speak: if down { store?.voice.press() } else { store?.voice.release() }   // mantenerlo pulsado también dicta
        case nil: break
        }
    }
    /// Pone en marcha los atajos guardados.
    func apply() {
        release(); notes = [:]
        guard let store, recording == nil else { return }
        for a in Action.allCases {
            guard let k = store[a] else { continue }
            let flags = [(NSEvent.ModifierFlags.control, controlKey), (.option, optionKey), (.shift, shiftKey), (.command, cmdKey)].reduce(0) { $0 | (k.mods.contains($1.0) ? $1.1 : 0) }
            var ref: EventHotKeyRef?
            if RegisterEventHotKey(UInt32(k.code), UInt32(flags), EventHotKeyID(signature: 0x5049_4E47, id: a.rawValue), GetApplicationEventTarget(), 0, &ref) == noErr { refs[a] = ref }
            else { notes[a] = T("macOS no deja usar %@: elige otro atajo", k.name) }
        }
    }
    private func release() { refs.values.forEach { UnregisterEventHotKey($0) }; refs = [:] }

    /// Cambia o quita un atajo. Los dos no pueden ser el mismo.
    @discardableResult func set(_ a: Action, _ k: Shortcut?, _ s: Store) -> Bool {
        stop()
        if let k, let o = s[a.other], o.code == k.code, o.mods == k.mods { notes[a] = T("Ping ya usa %@ para otra cosa: elige otro atajo", k.name); return false }
        s[a] = k; notes[a] = nil; if store != nil { apply() }
        return true
    }
    /// La siguiente combinación válida pasa a ser el atajo. Mientras, los actuales no actúan.
    func record(_ a: Action, _ s: Store) {
        let again = recording == a; stop()
        guard !again, let w = s.panel else { return }
        s.voice.cancel(); recording = a; notes[a] = nil; release(); w.makeKey()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self, weak s] e in
            MainActor.assumeIsolated {
                guard let self, let s else { return }
                let k = Shortcut(e)
                if k.code == kVK_Escape, k.mods.isEmpty { self.stop() }
                else if k.valid { self.set(a, k, s) }
                else { self.notes[a] = T("Usa ⌃ o ⌘ junto a otra tecla modificadora, o una tecla F") }
            }
            return nil
        }
        blur = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: w, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.stop() } }
    }
    func stop() {
        guard recording != nil else { return }
        recording = nil
        if let monitor { NSEvent.removeMonitor(monitor) }; monitor = nil
        if let blur { NotificationCenter.default.removeObserver(blur) }; blur = nil
        apply()
    }
}
