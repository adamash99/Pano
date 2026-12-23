import AppKit

enum Action: Hashable {
    case topHalf, bottomHalf, fullHeight
    case width(CGFloat)  // fraction of the screen
    case fill
    case center  // horizontally; in tiling mode, scrolls the strip instead of moving the window within it
    case moveLeft, moveRight, moveUp, moveDown
    case restore
    // Scrollable tiling only
    case toggleTiling
    case focusLeft, focusRight, focusUp, focusDown
}

/// Applies actions to the focused window. In tiling mode it only handles resizing and restoring.
/// Left edges snap to a 12-column grid so every width (sixths, quarters, thirds, halves) lines up.
final class WindowManager {
    /// Where a window was before we first changed it, plus the frame we last gave it.
    private struct History {
        let window: Window
        var original: CGRect
        var lastSet: CGRect
    }
    private var history: [History] = []

    func perform(_ action: Action, tiling: Bool) {
        guard let window = Window.focused() else { return NSSound.beep() }
        if action == .restore { return restore(window) }

        let current = window.frame
        let screen = window.screenArea
        let twelfth = screen.width / 12
        let slot = ((current.minX - screen.minX) / twelfth).rounded()
        let half = screen.height / 2
        var target = current

        switch action {
        case .topHalf:
            target.origin.y = screen.minY
            target.size.height = half
        case .bottomHalf:
            target.origin.y = screen.minY + half
            target.size.height = half
        case .fullHeight:
            target.origin.y = screen.minY
            target.size.height = screen.height
        case .width(let fraction):
            target.size.width = screen.width * fraction
            target.origin.x = screen.minX + slot * twelfth
        case .fill:
            target = screen
        case .center:
            target.origin.x = screen.midX - current.width / 2
        case .moveLeft:
            target.origin.x = screen.minX + (slot - 2) * twelfth
        case .moveRight:
            target.origin.x = screen.minX + (slot + 2) * twelfth
        case .moveUp:
            target.origin.y = screen.minY
        case .moveDown:
            target.origin.y = max(screen.minY, screen.maxY - current.height)
        default:
            return NSSound.beep()
        }

        // Keep the window inside the screen horizontally.
        target.origin.x = max(screen.minX, min(target.minX, screen.maxX - target.width))
        apply(target, to: window, tiling: tiling)
    }

    private func apply(_ target: CGRect, to window: Window, tiling: Bool) {
        let before = window.frame
        window.setFrame(target)
        let after = window.frame

        if let i = history.firstIndex(where: { $0.window == window }) {
            // If the user changed the window by hand since our last change, that becomes the new restore point.
            // In tiling mode the strip moves windows around, so only a new size counts.
            let lastSet = history[i].lastSet
            let changedByHand = tiling ? lastSet.size != before.size : lastSet != before
            if changedByHand { history[i].original = before }
            history[i].lastSet = after
        } else {
            history.append(History(window: window, original: before, lastSet: after))
        }
    }

    private func restore(_ window: Window) {
        guard let i = history.firstIndex(where: { $0.window == window }) else { return NSSound.beep() }
        window.setFrame(history[i].original)
        history.remove(at: i)
    }
}
