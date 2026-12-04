import AppKit

enum Action {
    case topHalf, bottomHalf, fullHeight
    case width(sixths: Int)
    case fill
    case moveLeft, moveRight, moveUp, moveDown
    case restore
}

/// Applies actions to the focused window. The screen is treated as 6 columns wide and 2 rows tall.
final class WindowManager {
    /// Where a window was before we first changed it, plus the frame we last gave it.
    private struct History {
        let element: AXUIElement
        var original: CGRect
        var lastSet: CGRect
    }
    private var history: [History] = []

    func perform(_ action: Action) {
        guard let window = Window.focused() else { return NSSound.beep() }
        if case .restore = action { return restore(window) }

        let current = window.frame
        let screen = window.screenArea
        let column = screen.width / 6
        let half = screen.height / 2
        let columnIndex = ((current.minX - screen.minX) / column).rounded()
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
        case .width(let sixths):
            target.size.width = column * CGFloat(sixths)
            target.origin.x = screen.minX + columnIndex * column
        case .fill:
            target = screen
        case .moveLeft:
            target.origin.x = screen.minX + (columnIndex - 1) * column
        case .moveRight:
            target.origin.x = screen.minX + (columnIndex + 1) * column
        case .moveUp:
            target.origin.y = screen.minY
        case .moveDown:
            target.origin.y = max(screen.minY, screen.maxY - current.height)
        case .restore:
            return
        }

        // Keep the window inside the screen horizontally.
        target.origin.x = max(screen.minX, min(target.minX, screen.maxX - target.width))
        apply(target, to: window)
    }

    private func apply(_ target: CGRect, to window: Window) {
        let before = window.frame
        window.setFrame(target)
        let after = window.frame

        if let i = history.firstIndex(where: { window.isSame(as: $0.element) }) {
            // If the user moved the window by hand since our last change, that becomes the new restore point.
            if history[i].lastSet != before { history[i].original = before }
            history[i].lastSet = after
        } else {
            history.append(History(element: window.element, original: before, lastSet: after))
        }
    }

    private func restore(_ window: Window) {
        guard let i = history.firstIndex(where: { window.isSame(as: $0.element) }) else { return NSSound.beep() }
        window.setFrame(history[i].original)
        history.remove(at: i)
    }
}
