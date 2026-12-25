import AppKit
import SwiftUI

/// Icono de la app: un punto en el centro del cuadrante superior derecho.
/// Sigue al sistema (no al modo claro/oscuro del panel): blanco y azul, o negro y verde ácido.
@MainActor enum AppIcon {
    private static var watch: NSKeyValueObservation?

    static func follow() {
        watch = NSApp.observe(\.effectiveAppearance, options: [.initial, .new]) { _, _ in
            MainActor.assumeIsolated { apply() }
        }
    }

    private static func apply() {
        let img = NSImage(size: NSSize(width: 1024, height: 1024))
        let light = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .aqua
        for px in [16, 32, 64, 128, 256, 512, 1024] { img.addRepresentation(draw(px, light: light)) }
        NSApp.applicationIconImage = img
        // macOS 15 no cambia solo el icono de una app: se guarda como icono propio del paquete.
        let path = Bundle.main.bundlePath
        if path.hasSuffix(".app") { NSWorkspace.shared.setIcon(img, forFile: path) }
    }

    static func draw(_ px: Int, light: Bool) -> NSBitmapImageRep {
        let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                                 hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState(); defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
        let k = CGFloat(px) / 1024, side = 824 * k, o = 100 * k   // cuadrícula de iconos de macOS
        func tile(_ inset: CGFloat) -> NSBezierPath {
            NSBezierPath(cgPath: RoundedRectangle(cornerRadius: 185 * k - inset, style: .continuous)
                .path(in: CGRect(x: o, y: o, width: side, height: side).insetBy(dx: inset, dy: inset)).cgPath)
        }
        // Borde fino para que no se pierda sobre un fondo del mismo color.
        (light ? NSColor(srgbRed: 0.81, green: 0.85, blue: 0.87, alpha: 1) : NSColor(srgbRed: 0.19, green: 0.20, blue: 0.18, alpha: 1)).setFill()
        tile(0).fill()
        (light ? NSColor.white : NSColor.black).setFill()
        tile(max(6 * k, 0.5)).fill()
        (light ? NSColor(srgbRed: 0, green: 0x55 / 255, blue: 1, alpha: 1) : NSColor(srgbRed: 0xC8 / 255, green: 1, blue: 0x2E / 255, alpha: 1)).setFill()
        let d = side * 0.27, c = o + side * 0.75
        NSBezierPath(ovalIn: CGRect(x: c - d / 2, y: c - d / 2, width: d, height: d)).fill()
        return r
    }

    /// `Ping --iconset carpeta [--dark]`: lo usa build.sh para el icono de partida.
    static func export(_ dir: String, light: Bool) throws {
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        for s in [16, 32, 128, 256, 512] { for x in [1, 2] {
            try draw(s * x, light: light).representation(using: .png, properties: [:])!
                .write(to: URL(fileURLWithPath: "\(dir)/icon_\(s)x\(s)\(x == 2 ? "@2x" : "").png"))
        } }
    }
}
