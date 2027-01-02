import SwiftUI
import Combine
import PingCore

signal(SIGPIPE, SIG_IGN)
// launchd da 256 ficheros por proceso; cada sesión en espera y cada terminal ocupan uno.
var lim = rlimit(); getrlimit(RLIMIT_NOFILE, &lim); lim.rlim_cur = min(10240, lim.rlim_max); setrlimit(RLIMIT_NOFILE, &lim)
let args = CommandLine.arguments, env = ProcessInfo.processInfo.environment

@MainActor final class App: NSObject, NSApplicationDelegate {
    let store = Store(), server = SocketServer()
    var panel: PingPanel!, bag = Set<AnyCancellable>(), timer: Timer?, beat: Timer?, orphan: Timer?

    func applicationDidFinishLaunching(_ n: Notification) {
        panel = PingPanel(store); store.panel = panel; store.theme(); Files.clean()
        if let i = args.firstIndex(of: "--shots") { panel.offscreen = true; store.demo = true; return shots(args[i + 1]) }
        if args.contains("--demo") { store.demo = true; Demo.load(store, "wait") }
        else {
            let test = env["PING_TEST"] == "1"
            guard server.start({ [store] m, c in
                if test, let t = m["test"] as? String { Demo.command(store, t, m, c) } else if m["editor"] != nil { store.editors.receive(m, c) } else { store.receive(m, c) }
            }) else { print(T("Ping ya está abierto.")); return NSApp.terminate(nil) }
            store.sync()
            timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [store] _ in MainActor.assumeIsolated { store.sync() } }
            beat = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [store] _ in MainActor.assumeIsolated { store.pulse() } }
            // Si matan las pruebas a la fuerza, su Ping no se queda en pantalla: ignora los clics y no se podría cerrar.
            if test { orphan = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in if getppid() == 1 { exit(0) } } }
        }
        AppIcon.follow()
        panel.place(false); panel.orderFrontRegardless()
        // Solo toma el teclado cuando el usuario abre una sesión para escribir, no cuando se abre sola al terminar.
        store.$selected.removeDuplicates().sink { [panel, store] id in
            guard let id, id != store.popped else { return }
            if Jump.testing { Jump.log.append("teclado:" + id) } else { panel?.makeKey() }
        }.store(in: &bag)
        store.$mode.removeDuplicates().sink { [panel] m in if m == .min, panel?.isKeyWindow == true { panel?.orderOut(nil); panel?.orderFrontRegardless() } }.store(in: &bag)
        if !Jump.testing { HotKey.shared.start(store) }
    }

    /// Abrir Ping estando ya abierto, p. ej. desde el Launchpad: enseña el panel, o lo que esté esperando respuesta.
    func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows: Bool) -> Bool {
        store.show(); panel.orderFrontRegardless(); return false
    }

    /// Capturas de cada estado para revisar el diseño: `Ping --shots carpeta`
    func shots(_ dir: String) {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        panel.place(false); panel.orderFrontRegardless()
        let keep = store.vertical, tone = store.light, lang = store.lang
        if let i = args.firstIndex(of: "--lang"), i + 1 < args.count, let l = Lang(rawValue: args[i + 1]) { store.lang = l }
        store.light = args.contains("--light"); let wide = store.big; store.big = args.contains("--big")
        // Con --size 420x600, las capturas de ese tamaño; si no, el automático. Las preferencias se restauran al acabar.
        let kept = [false, true].map { v in store.vertical = v; return store.size }, pill = store.pill
        let z = args.firstIndex(of: "--size").flatMap { $0 + 1 < args.count ? args[$0 + 1].split(separator: "x").compactMap { Double($0) } : nil } ?? []
        for v in [false, true] { store.vertical = v; store.size = z.count == 2 ? .init(width: z[0], height: z[1]) : .zero }
        store.pill = args.firstIndex(of: "--pill").flatMap { $0 + 1 < args.count ? Double(args[$0 + 1]) : nil } ?? 1
        Task { @MainActor in
            let only = env["SHOTS"]?.split(separator: ",").map(String.init)   // p. ej. SHOTS=term,panel
            for v in [false, true] { for n in Demo.scenes where only?.contains(n) ?? true {
                store.vertical = v; Demo.load(store, n)
                try? await Task.sleep(for: .milliseconds(n.hasSuffix("term") ? 6000 : 300))
                if n.hasSuffix("term"), let t = store.terms.active("/x/web") { print(v, n, t.view.frame, t.view.getTerminal().cols, String(decoding: t.view.getTerminal().getBufferAsData(), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)) }
                guard let img = windowImage(panel.windowNumber) else { print("sin imagen"); continue }
                let r = NSBitmapImageRep(cgImage: img)
                try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/\(v ? "v" : "h")-\(n).png"))
            } }
            for v in [false, true] { store.vertical = v; store.size = kept[v ? 1 : 0] }; store.pill = pill
            store.vertical = keep; store.light = tone; store.lang = lang; store.big = wide; NSApp.terminate(nil)
        }
    }
}

/// Imagen de una ventana propia tal como la compone el sistema (no necesita permisos).
func windowImage(_ n: Int) -> CGImage? {
    typealias F = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
    guard let p = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { return nil }
    return unsafeBitCast(p, to: F.self)(.null, 8, UInt32(n), 1)?.takeRetainedValue()
}

let app = NSApplication.shared
if let i = args.firstIndex(of: "--iconset"), i + 1 < args.count {
    do { try MainActor.assumeIsolated { try AppIcon.export(args[i + 1], light: !args.contains("--dark")) }; exit(0) } catch { print(error); exit(1) }
}
let delegate = MainActor.assumeIsolated { App() }
app.delegate = delegate
app.setActivationPolicy(.accessory)
// Menú mínimo: sin él no funcionan copiar y pegar en el campo de texto.
let menu = NSMenu(), item = NSMenuItem(), edit = NSMenu(title: T("Edición"))
for (t, a, k) in [(T("Cortar"), #selector(NSText.cut(_:)), "x"), (T("Copiar"), #selector(NSText.copy(_:)), "c"), (T("Pegar"), #selector(NSText.paste(_:)), "v"), (T("Seleccionar todo"), #selector(NSText.selectAll(_:)), "a")] { edit.addItem(withTitle: t, action: a, keyEquivalent: k) }
item.submenu = edit; menu.addItem(item); app.mainMenu = menu
app.run()
