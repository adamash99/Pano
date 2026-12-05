import AppKit

/// The menu bar icon: the app icon's tile layout, outlined when tiling mode is off and filled when it's on.
func menuBarIcon(tiling: Bool) -> NSImage {
    let image = NSImage(size: NSSize(width: 20, height: 16), flipped: true) { _ in
        let tiles = [
            NSRect(x: 1, y: 1, width: 6, height: 14),        // tall tile on the left
            NSRect(x: 9, y: 1, width: 10, height: 6),        // wide tile, top right
            NSRect(x: 9, y: 9, width: 4, height: 6),         // small tiles, bottom right
            NSRect(x: 15, y: 9, width: 4, height: 6),
        ]
        NSColor.black.set()
        for tile in tiles {
            if tiling {
                NSBezierPath(roundedRect: tile, xRadius: 1.5, yRadius: 1.5).fill()
            } else {
                let path = NSBezierPath(roundedRect: tile.insetBy(dx: 0.5, dy: 0.5), xRadius: 1, yRadius: 1)
                path.lineWidth = 1
                path.stroke()
            }
        }
        return true
    }
    image.isTemplate = true  // lets macOS color it for light/dark menu bars
    image.accessibilityDescription = "Pano"
    return image
}
