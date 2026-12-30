import AppKit
import Carbon.HIToolbox

/// Combinación de teclas. `key` es lo que se enseña: depende del teclado con el que se grabó.
struct Shortcut: Equatable {
    let code: Int, mods: NSEvent.ModifierFlags, key: String
    static let all: NSEvent.ModifierFlags = [.control, .option, .shift, .command]
    static let standard = Shortcut(code: kVK_ANSI_P, mods: [.control, .option], key: "P")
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

/// Registra el atajo en macOS (no necesita permisos) y graba uno nuevo.
@MainActor final class HotKey: ObservableObject {
    static let shared = HotKey()
    @Published private(set) var recording = false
    @Published private(set) var note: String?
    private weak var store: Store?
    private var ref: EventHotKeyRef?, monitor: Any?, blur: Any?

    /// Las pruebas y las capturas no llaman aquí: no cogen teclas del usuario.
    func start(_ s: Store) {
        store = s
        var kind = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            MainActor.assumeIsolated { HotKey.shared.store?.toggle() }; return noErr
        }, 1, &kind, nil, nil)
        apply()
    }
    /// Pone en marcha el atajo guardado.
    func apply() {
        release(); note = nil
        guard let k = store?.shortcut, !recording else { return }
        let flags = [(NSEvent.ModifierFlags.control, controlKey), (.option, optionKey), (.shift, shiftKey), (.command, cmdKey)].reduce(0) { $0 | (k.mods.contains($1.0) ? $1.1 : 0) }
        if RegisterEventHotKey(UInt32(k.code), UInt32(flags), EventHotKeyID(signature: 0x5049_4E47, id: 1), GetApplicationEventTarget(), 0, &ref) != noErr {
            ref = nil; note = T("macOS no deja usar %@: elige otro atajo", k.name)
        }
    }
    private func release() { if let ref { UnregisterEventHotKey(ref) }; ref = nil }

    /// La siguiente combinación válida pasa a ser el atajo. Mientras, el actual no actúa.
    func record(_ s: Store) {
        if recording { return stop() }
        guard let w = s.panel else { return }
        recording = true; note = nil; release(); w.makeKey()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self, weak s] e in
            MainActor.assumeIsolated {
                guard let self, let s else { return }
                let k = Shortcut(e)
                if k.code == kVK_Escape, k.mods.isEmpty { self.stop() }
                else if k.valid { s.shortcut = k; self.stop() }
                else { self.note = T("Usa ⌃ o ⌘ junto a otra tecla modificadora, o una tecla F") }
            }
            return nil
        }
        blur = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: w, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.stop() } }
    }
    func stop() {
        guard recording else { return }
        recording = false
        if let monitor { NSEvent.removeMonitor(monitor) }; monitor = nil
        if let blur { NotificationCenter.default.removeObserver(blur) }; blur = nil
        apply()
    }
}
