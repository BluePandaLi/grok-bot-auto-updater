import AppKit
import Foundation

/// Generate AppIcon.icns and MenuBarIcon.png for Grok Bot Keeper (menu bar companion).
/// Teal circle + white up-arrow. Not the official Grok Bot mark.

func drawIcon(size: CGFloat, template: Bool) -> NSImage {
    let img = NSImage(size: NSSize(width: size, height: size))
    img.lockFocus()
    defer { img.unlockFocus() }

    let rect = NSRect(x: 0, y: 0, width: size, height: size)
    NSColor.clear.setFill()
    rect.fill()

    let inset = size * 0.02
    let outer = rect.insetBy(dx: inset, dy: inset)
    let ringWidth = size * 0.08
    let inner = outer.insetBy(dx: ringWidth, dy: ringWidth)

    if template {
        NSColor.black.setStroke()
        let ring = NSBezierPath(ovalIn: outer)
        ring.lineWidth = ringWidth
        ring.stroke()
        NSColor.black.setFill()
    } else {
        NSColor(calibratedRed: 20 / 255, green: 110 / 255, blue: 120 / 255, alpha: 1).setFill()
        NSBezierPath(ovalIn: outer).fill()
        NSColor(calibratedRed: 32 / 255, green: 160 / 255, blue: 168 / 255, alpha: 1).setFill()
        NSBezierPath(ovalIn: inner).fill()
        NSColor.white.setFill()
    }

    let cx = size / 2
    let cy = size / 2
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: cx, y: cy + size * 0.22))
    arrow.line(to: NSPoint(x: cx - size * 0.22, y: cy - size * 0.02))
    arrow.line(to: NSPoint(x: cx - size * 0.09, y: cy - size * 0.02))
    arrow.line(to: NSPoint(x: cx - size * 0.09, y: cy - size * 0.22))
    arrow.line(to: NSPoint(x: cx + size * 0.09, y: cy - size * 0.22))
    arrow.line(to: NSPoint(x: cx + size * 0.09, y: cy - size * 0.02))
    arrow.line(to: NSPoint(x: cx + size * 0.22, y: cy - size * 0.02))
    arrow.close()
    arrow.fill()

    return img
}

func writePNG(_ image: NSImage, to url: URL) throws {
    guard let tiff = image.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let png = rep.representation(using: .png, properties: [:]) else {
        throw NSError(
            domain: "generate_icon",
            code: 1,
            userInfo: [NSLocalizedDescriptionKey: "Failed to encode PNG"]
        )
    }
    try png.write(to: url)
}

func main() throws {
    let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    let assets = here.appendingPathComponent("assets")
    try FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)

    let menuBar = assets.appendingPathComponent("MenuBarIcon.png")
    try writePNG(drawIcon(size: 36, template: true), to: menuBar)
    print("Wrote \(menuBar.path)")

    let tmp = FileManager.default.temporaryDirectory
        .appendingPathComponent("gbu-iconset-\(UUID().uuidString)")
    let iconset = tmp.appendingPathComponent("AppIcon.iconset")
    try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tmp) }

    let sizes = [16, 32, 128, 256, 512]
    for base in sizes {
        for (scale, suffix) in [(1, ""), (2, "@2x")] {
            let px = base * scale
            let name = "icon_\(base)x\(base)\(suffix).png"
            try writePNG(
                drawIcon(size: CGFloat(px), template: false),
                to: iconset.appendingPathComponent(name)
            )
        }
    }

    let icns = assets.appendingPathComponent("AppIcon.icns")
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
    proc.arguments = ["-c", "icns", "-o", icns.path, iconset.path]
    try proc.run()
    proc.waitUntilExit()
    guard proc.terminationStatus == 0 else {
        throw NSError(
            domain: "generate_icon",
            code: Int(proc.terminationStatus),
            userInfo: [NSLocalizedDescriptionKey: "iconutil failed"]
        )
    }
    print("Wrote \(icns.path)")
}

do {
    try main()
} catch {
    fputs("error: \(error)\n", stderr)
    exit(1)
}
