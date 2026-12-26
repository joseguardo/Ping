import SwiftUI
import UniformTypeIdentifiers
import PingCore

/// Archivos y capturas que se adjuntan a un prompt. Al agente se le pasa la ruta y él los abre.
@MainActor enum Files {
    static let dir = Paths.home + "/files"

    static func pick(from cwd: String, over panel: NSWindow?, _ done: @escaping ([URL]) -> Void) {
        let p = NSOpenPanel(); p.allowsMultipleSelection = true; p.canChooseDirectories = true; p.canChooseFiles = true
        p.prompt = T("Adjuntar"); p.message = T("Elige lo que quieres enviar al agente"); p.level = .popUpMenu
        if FileManager.default.fileExists(atPath: cwd) { p.directoryURL = URL(fileURLWithPath: cwd) }
        NSApp.activate()
        p.begin { r in done(r == .OK ? p.urls : []); panel?.makeKey() }
    }

    static func folder(_ done: @escaping (String) -> Void) {
        let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false; p.canCreateDirectories = true
        p.prompt = T("Elegir"); p.message = T("Carpeta de la nueva sesión"); p.level = .popUpMenu
        NSApp.activate()
        p.begin { r in if r == .OK, let u = p.url { done(u.path) } }
    }

    static func sound(over panel: NSWindow?, _ done: @escaping (URL) -> Void) {
        let p = NSOpenPanel(); p.canChooseDirectories = false; p.allowedContentTypes = [.audio]
        p.prompt = T("Usar"); p.message = T("Elige un sonido: MP3, WAV, M4A, AIFF…"); p.level = .popUpMenu
        NSApp.activate()
        p.begin { r in if r == .OK, let u = p.url { done(u) }; panel?.makeKey() }
    }

    enum Shot { case ok(URL), cancelled, denied }
    /// Selección de zona del propio macOS (Espacio: una ventana; Esc: cancelar). Ping se aparta mientras tanto.
    static func capture(hiding panel: NSWindow?, _ done: @escaping (Shot) -> Void) {
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else { return done(.denied) }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmmss"
        let url = URL(fileURLWithPath: "\(dir)/captura-\(f.string(from: Date())).png")
        panel?.orderOut(nil)
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = ["-i", "-o", "-x", url.path]
        let back: @MainActor () -> Void = {
            panel?.orderFrontRegardless(); panel?.makeKey()
            done(FileManager.default.fileExists(atPath: url.path) ? .ok(url) : .cancelled)
        }
        p.terminationHandler = { _ in Task { @MainActor in back() } }
        do { try p.run() } catch { back() }
    }
    /// Las capturas se borran a los 7 días.
    static func clean() {
        let fm = FileManager.default
        for n in (try? fm.contentsOfDirectory(atPath: dir)) ?? [] where n.hasPrefix("captura-") {
            if let d = (try? fm.attributesOfItem(atPath: dir + "/" + n))?[.creationDate] as? Date, d.timeIntervalSinceNow < -604_800 { try? fm.removeItem(atPath: dir + "/" + n) }
        }
    }
}

struct IconButton: View {
    let icon: String, name: String, size: CGFloat, tint: Color, act: () -> Void
    init(icon: String, name: String, size: CGFloat = 14, tint: Color = .fg, act: @escaping () -> Void) { self.icon = icon; self.name = name; self.size = size; self.tint = tint; self.act = act }
    @State private var over = false
    var body: some View {
        Button(action: act) {
            Image(systemName: icon).font(.system(size: size)).foregroundStyle(over ? .onAcid : tint).frame(width: size * 2, height: size + 12)
                .background(over ? Color.acid : .clear).contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { over = $0 }.help(name).accessibilityLabel(name)
    }
}

/// Adjunto pendiente de enviar: miniatura o icono, nombre y botón para quitarlo.
struct Chip: View {
    let url: URL, remove: () -> Void
    var body: some View {
        HStack(spacing: 5) {
            Group {
                if UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true, let i = NSImage(contentsOf: url) { Image(nsImage: i).resizable().aspectRatio(contentMode: .fill) }
                else { Image(systemName: url.hasDirectoryPath ? "folder" : "doc").font(.system(size: 10)) }
            }.frame(width: 18, height: 16).clipped()
            Text(url.lastPathComponent).lineLimit(1).truncationMode(.middle).frame(maxWidth: 110)
            Hover(act: remove) { Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).foregroundStyle(Color.dim).frame(width: 16, height: 18) }.help(T("Quitar")).accessibilityLabel(T("Quitar %@", url.lastPathComponent))
        }.font(ui(11)).padding(.leading, 4).frame(height: 22).background(Color.off).help(url.path)
    }
}
