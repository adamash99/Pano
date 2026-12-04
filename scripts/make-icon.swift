// Draws the app icon and writes Resources/AppIcon.icns.
// Run from the repo root: swift scripts/make-icon.swift
import AppKit

func drawIcon(size: CGFloat) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = size / 1024  // everything below is laid out on a 1024pt canvas

    // Background squircle, inset per Apple's macOS icon grid.
    let body = NSRect(x: 100, y: 100, width: 824, height: 824).scaled(s)
    let bodyPath = NSBezierPath(roundedRect: body, xRadius: 185 * s, yRadius: 185 * s)
    let shadow = NSShadow()
    shadow.shadowColor = .black.withAlphaComponent(0.35)
    shadow.shadowBlurRadius = 24 * s
    shadow.shadowOffset = NSSize(width: 0, height: -10 * s)
    NSGraphicsContext.saveGraphicsState()
    shadow.set()
    bodyPath.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: NSColor(red: 0.16, green: 0.20, blue: 0.45, alpha: 1),
               ending: NSColor(red: 0.36, green: 0.27, blue: 0.85, alpha: 1))!.draw(in: bodyPath, angle: 60)

    // A 6 x 2 grid of windows.
    let area = NSRect(x: 190, y: 250, width: 644, height: 524)
    let gap: CGFloat = 22
    let col = (area.width + gap) / 6, row = (area.height + gap) / 2
    func tile(_ c: Int, _ r: Int, cols: Int, rows: Int, _ color: NSColor) {
        let rect = NSRect(x: area.minX + CGFloat(c) * col, y: area.maxY - CGFloat(r + rows) * row + gap,
                          width: CGFloat(cols) * col - gap, height: CGFloat(rows) * row - gap).scaled(s)
        color.setFill()
        NSBezierPath(roundedRect: rect, xRadius: 34 * s, yRadius: 34 * s).fill()
    }
    tile(0, 0, cols: 2, rows: 2, .white)
    tile(2, 0, cols: 4, rows: 1, NSColor(red: 0.55, green: 0.90, blue: 1.0, alpha: 1))
    tile(2, 1, cols: 2, rows: 1, .white.withAlphaComponent(0.35))
    tile(4, 1, cols: 2, rows: 1, .white.withAlphaComponent(0.6))

    NSGraphicsContext.current = nil
    return rep
}

extension NSRect {
    func scaled(_ s: CGFloat) -> NSRect { NSRect(x: minX * s, y: minY * s, width: width * s, height: height * s) }
}

let iconset = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try! FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = scale == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@2x.png"
        let png = drawIcon(size: CGFloat(points * scale)).representation(using: .png, properties: [:])!
        try! png.write(to: iconset.appendingPathComponent(name))
    }
}
try! FileManager.default.createDirectory(atPath: "Resources", withIntermediateDirectories: true)
try! drawIcon(size: 1024).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "Resources/AppIcon.png"))

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"]
try! iconutil.run()
iconutil.waitUntilExit()
print("Wrote Resources/AppIcon.icns")
