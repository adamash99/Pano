import AppKit

/// A window of another app, moved and resized through the macOS Accessibility API.
/// Frames use Accessibility coordinates: origin at the top-left of the main display, y grows downward.
struct Window: Hashable {
    let element: AXUIElement

    static func == (a: Window, b: Window) -> Bool { CFEqual(a.element, b.element) }
    func hash(into hasher: inout Hasher) { hasher.combine(CFHash(element)) }

    static func focused() -> Window? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let window: AXUIElement? = attribute(AXUIElementCreateApplication(app.processIdentifier), kAXFocusedWindowAttribute)
        return window.map(Window.init)
    }

    /// Every normal, visible window of every app.
    static func all() -> [Window] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && !$0.isHidden }
            .flatMap { app -> [Window] in
                let windows: [AXUIElement]? = attribute(AXUIElementCreateApplication(app.processIdentifier), kAXWindowsAttribute)
                return (windows ?? []).map(Window.init)
            }
            .filter(\.isTileable)
    }

    enum State {
        case tileable  // a normal window that's open and not minimized
        case notTileable  // a dialog or panel, or minimized or closed
        case notResponding  // the app is running but too busy to answer, so we can't tell
    }

    var state: State {
        // Give up on a busy app quickly, so it doesn't freeze Pano too.
        AXUIElementSetMessagingTimeout(element, 0.25)
        defer { AXUIElementSetMessagingTimeout(element, 0) }  // 0 means the default

        var subrole: CFTypeRef?, minimized: CFTypeRef?
        var error = AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subrole)
        if error == .success {
            error = AXUIElementCopyAttributeValue(element, kAXMinimizedAttribute as CFString, &minimized)
        }
        // An app that has quit gives the same error as a busy one.
        if error == .cannotComplete, NSRunningApplication(processIdentifier: pid) != nil { return .notResponding }
        return subrole as? String == kAXStandardWindowSubrole && minimized as? Bool == false ? .tileable : .notTileable
    }

    var isTileable: Bool { state == .tileable }

    /// False while the Mac is locked, its display is asleep, or another user is logged in.
    /// macOS doesn't report windows reliably then.
    static var canReadWindows: Bool {
        guard !NSScreen.screens.isEmpty, CGDisplayIsAsleep(CGMainDisplayID()) == 0,
              let session = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        let locked = session["CGSSessionScreenIsLocked"] as? Bool ?? false
        let onScreen = session[kCGSessionOnConsoleKey] as? Bool ?? false
        return onScreen && !locked
    }

    var frame: CGRect {
        var origin = CGPoint.zero, size = CGSize.zero
        if let value: AXValue = Window.attribute(element, kAXPositionAttribute) { AXValueGetValue(value, .cgPoint, &origin) }
        if let value: AXValue = Window.attribute(element, kAXSizeAttribute) { AXValueGetValue(value, .cgSize, &size) }
        return CGRect(origin: origin, size: size)
    }

    func setFrame(_ frame: CGRect) {
        // Some apps animate and fight resizes while "enhanced user interface" is on, so pause it.
        let app = AXUIElementCreateApplication(pid)
        let enhancedUI = "AXEnhancedUserInterface"
        let wasEnhanced: Bool? = Window.attribute(app, enhancedUI)
        if wasEnhanced == true { AXUIElementSetAttributeValue(app, enhancedUI as CFString, kCFBooleanFalse) }

        // Position is set twice: macOS may shrink a resize that would run off-screen from the old position.
        move(to: frame.origin)
        setSize(frame.size)
        move(to: frame.origin)

        if wasEnhanced == true { AXUIElementSetAttributeValue(app, enhancedUI as CFString, kCFBooleanTrue) }
    }

    /// Brings the window to the front and gives it keyboard focus.
    func focus() {
        AXUIElementPerformAction(element, kAXRaiseAction as CFString)
        NSRunningApplication(processIdentifier: pid)?.activate()
    }

    /// Usable area (minus menu bar and Dock) of the screen this window is mostly on.
    var screenArea: CGRect {
        let frame = self.frame
        func overlap(_ screen: NSScreen) -> CGFloat {
            let r = Window.flipped(screen.frame).intersection(frame)
            return r.isNull ? 0 : r.width * r.height
        }
        let screen = NSScreen.screens.max { overlap($0) < overlap($1) } ?? NSScreen.screens[0]
        return Window.flipped(screen.visibleFrame)
    }

    /// Usable area of every connected screen.
    static var screenAreas: [CGRect] { NSScreen.screens.map { flipped($0.visibleFrame) } }

    /// NSScreen uses bottom-left origin coordinates; this flips them to match the window's.
    private static func flipped(_ r: CGRect) -> CGRect {
        CGRect(x: r.minX, y: NSScreen.screens[0].frame.height - r.maxY, width: r.width, height: r.height)
    }

    /// The process ID of the app that owns the window.
    var pid: pid_t {
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        return pid
    }

    func move(to point: CGPoint) {
        var point = point
        AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, AXValueCreate(.cgPoint, &point)!)
    }

    private func setSize(_ size: CGSize) {
        var size = size
        AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, AXValueCreate(.cgSize, &size)!)
    }

    private static func attribute<T>(_ element: AXUIElement, _ name: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value as? T
    }
}
