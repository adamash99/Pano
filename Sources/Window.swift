import AppKit

/// A window of another app, moved and resized through the macOS Accessibility API.
/// Frames use Accessibility coordinates: origin at the top-left of the main display, y grows downward.
struct Window {
    let element: AXUIElement

    static func focused() -> Window? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &value) == .success,
              let value else { return nil }
        return Window(element: value as! AXUIElement)
    }

    func isSame(as other: AXUIElement) -> Bool {
        CFEqual(element, other)
    }

    var frame: CGRect {
        var origin = CGPoint.zero, size = CGSize.zero
        var value: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &value) == .success {
            AXValueGetValue(value as! AXValue, .cgPoint, &origin)
        }
        if AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &value) == .success {
            AXValueGetValue(value as! AXValue, .cgSize, &size)
        }
        return CGRect(origin: origin, size: size)
    }

    func setFrame(_ frame: CGRect) {
        // Some apps animate and fight resizes while "enhanced user interface" is on, so pause it.
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        let app = AXUIElementCreateApplication(pid)
        let enhancedUI = "AXEnhancedUserInterface" as CFString
        var wasEnhanced: CFTypeRef?
        AXUIElementCopyAttributeValue(app, enhancedUI, &wasEnhanced)
        let restoreEnhanced = (wasEnhanced as? Bool) == true
        if restoreEnhanced { AXUIElementSetAttributeValue(app, enhancedUI, kCFBooleanFalse) }

        // Position is set twice: macOS may shrink a resize that would run off-screen from the old position.
        setPosition(frame.origin)
        setSize(frame.size)
        setPosition(frame.origin)

        if restoreEnhanced { AXUIElementSetAttributeValue(app, enhancedUI, kCFBooleanTrue) }
    }

    private func setPosition(_ point: CGPoint) {
        var point = point
        AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, AXValueCreate(.cgPoint, &point)!)
    }

    private func setSize(_ size: CGSize) {
        var size = size
        AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, AXValueCreate(.cgSize, &size)!)
    }

    /// Usable area (minus menu bar and Dock) of the screen this window is mostly on.
    var screenArea: CGRect {
        let mainHeight = NSScreen.screens[0].frame.height
        // NSScreen uses bottom-left origin coordinates; flip them to match the window's.
        func flipped(_ r: CGRect) -> CGRect {
            CGRect(x: r.minX, y: mainHeight - r.maxY, width: r.width, height: r.height)
        }
        let frame = self.frame
        func overlap(_ screen: NSScreen) -> CGFloat {
            let r = flipped(screen.frame).intersection(frame)
            return r.isNull ? 0 : r.width * r.height
        }
        let screen = NSScreen.screens.max { overlap($0) < overlap($1) } ?? NSScreen.screens[0]
        return flipped(screen.visibleFrame)
    }
}
