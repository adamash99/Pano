import AppKit

/// Scrollable tiling: every window on the screen sits on a horizontal strip that can be wider than the screen.
/// Windows keep their size and pack edge to edge, each taking the left-most, then highest, free spot.
/// The screen scrolls along the strip (four-finger swipe, or automatically to show the focused window).
final class ScrollingTiler {
    private struct Placement {
        let window: Window
        let rect: CGRect  // on the strip, where x = 0 is the strip's left end
    }

    private enum Direction { case left, right, up, down }

    private var screen: CGRect
    /// Windows claim spots on the strip in this order. Minimized and hidden ones keep their place in line but take no room.
    private var order: [Window] = []
    private var shown: Set<Window> = []  // the windows in `order` that aren't minimized or hidden
    private var busyApps: Set<pid_t> = []  // apps too busy to answer, whose windows are left alone until they do
    private var placements: [Placement] = []
    private var focused: Window
    private var scroll: CGFloat = 0  // how far the screen has scrolled along the strip, in points
    /// The window the user last centered. It stays centered even past the strip's ends, until the strip is scrolled.
    private var centered: Window?
    private var originalFrames: [(window: Window, frame: CGRect)] = []
    private var timer: Timer?
    private var nextSync = Date.distantPast
    private var nextScan = Date.distantPast  // when to look for windows opened in the background
    private var scrollPending = false
    private var animation: Timer?
    private let animationDuration = 0.2  // seconds
    private var momentum: Timer?  // keeps the strip gliding after the fingers lift
    private var recentSwipes: [(time: TimeInterval, points: CGFloat)] = []  // for measuring swipe speed
    /// Where we last put each window, so windows that aren't changing position don't get moved again.
    private var lastPositions: [Window: CGPoint] = [:]
    /// After we switch focus ourselves, macOS takes a moment to report it. Ignore its stale answer until then.
    private var ignoreFocusChangesUntil = Date.distantPast

    /// Tiles every window on the focused window's screen, starting from their current left-to-right order.
    init?() {
        guard let current = Window.focused() else { return nil }
        let screen = current.screenArea
        self.screen = screen
        order = Window.all()
            .filter { $0.screenArea == screen }
            .sorted { ($0.frame.minX, $0.frame.minY) < ($1.frame.minX, $1.frame.minY) }
        guard let first = order.first else { return nil }
        shown = Set(order)
        focused = order.contains(current) ? current : first
        originalFrames = order.map { ($0, $0.frame) }

        arrange()
        reveal(focused)
        applyScroll()
        // Polling is the simplest way to notice windows opening, closing, resizing and gaining focus across every app.
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.sync() }
    }

    /// Ends tiling and puts every window back where it was before tiling started.
    func stop() {
        timer?.invalidate()
        animation?.invalidate()
        momentum?.invalidate()
        for (window, frame) in originalFrames where window.state != .notResponding {
            window.setFrame(frame)
        }
    }

    /// Handles arrow keys and centering. Returns false for actions tiling mode doesn't handle.
    func perform(_ action: Action) -> Bool {
        if action == .center {
            momentum?.invalidate()
            center(focused)
            applyScroll()
            return true
        }
        let directions: [Action: (Direction, focus: Bool)] = [
            .moveLeft: (.left, false), .moveRight: (.right, false), .moveUp: (.up, false), .moveDown: (.down, false),
            .focusLeft: (.left, true), .focusRight: (.right, true), .focusUp: (.up, true), .focusDown: (.down, true),
        ]
        guard let (direction, focus) = directions[action] else { return false }
        momentum?.invalidate()
        guard let other = neighbor(of: focused, toward: direction) else {
            NSSound.beep()
            return true
        }
        if focus {
            other.focus()
            ignoreFocusChangesUntil = Date().addingTimeInterval(0.5)
            focused = other
        } else {
            // Trade places in the fill order, so the window lands where its neighbor was.
            let a = order.firstIndex(of: focused)!, b = order.firstIndex(of: other)!
            order.swapAt(a, b)
            arrange()
        }
        reveal(focused)
        applyScroll()
        return true
    }

    /// Re-packs the grid, e.g. after a shortcut resized a window.
    func refresh() {
        arrange()
        applyScroll()
    }

    /// Scrolls the strip by a horizontal finger movement, given as a fraction of the trackpad's width.
    func swipe(by fraction: CGFloat) {
        momentum?.invalidate()
        // Content follows the fingers, like scrolling a page.
        let points = -fraction * screen.width * Settings.swipeSpeed
        let now = ProcessInfo.processInfo.systemUptime
        recentSwipes.append((now, points))
        recentSwipes.removeAll { now - $0.time > 0.1 }
        scrollStrip(by: points)
    }

    /// When the fingers lift, keeps the strip gliding at the swipe's speed and gradually slows it down.
    func swipeEnded() {
        let now = ProcessInfo.processInfo.systemUptime
        recentSwipes.removeAll { now - $0.time > 0.1 }
        guard let first = recentSwipes.first, recentSwipes.count > 1 else { return }
        var velocity = recentSwipes.map(\.points).reduce(0, +) / max(now - first.time, 1.0 / 60)  // points per second
        recentSwipes = []

        var lastTick = now
        momentum = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
            guard let self else { return timer.invalidate() }
            let now = ProcessInfo.processInfo.systemUptime
            let elapsed = now - lastTick
            lastTick = now
            velocity *= pow(0.0005, elapsed)  // sheds speed fast, so the glide is a short settle rather than a long coast
            let before = self.scroll
            self.scrollStrip(by: velocity * elapsed)
            if abs(velocity) < 60 || self.scroll == before { timer.invalidate() }
        }
    }

    private func scrollStrip(by points: CGFloat) {
        let before = scroll
        centered = nil
        scroll += points
        clampScroll(from: before)
        // Trackpad events arrive faster than windows can move, so only move them once per batch of events.
        if !scrollPending {
            scrollPending = true
            DispatchQueue.main.async { [weak self] in
                self?.scrollPending = false
                self?.applyScroll(animated: false)
            }
        }
    }

    /// Picks up windows that closed, opened, hid, resized, or gained focus since the last check.
    private func sync() {
        let start = Date()
        guard start > nextSync, Window.canReadWindows else { return }
        // Waiting on a busy app makes a check slow. Resting afterwards keeps Pano responsive.
        defer { nextSync = Date().addingTimeInterval(Date().timeIntervalSince(start) * 2) }

        var changed = updateWindowStates()
        var revealFocused = false

        // The strip's screen was unplugged or changed size: move to the screen macOS put the focused window on.
        if !Window.screenAreas.contains(screen) {
            screen = focused.screenArea
            changed = true
            revealFocused = true
        }

        if Date() > ignoreFocusChangesUntil, let current = Window.focused(timeout: Window.quickTimeout), current != focused {
            if !order.contains(current), current.isTileable, current.screenArea == screen {
                join(current)
                changed = true
            }
            if shown.contains(current) {
                focused = current
                revealFocused = true
            }
        }
        let mouseIsUp = NSEvent.pressedMouseButtons == 0
        if mouseIsUp, Date() > nextScan {
            nextScan = Date().addingTimeInterval(1)
            if joinBackgroundWindows() { changed = true }
        }
        if !shown.contains(focused), let first = order.first(where: shown.contains) {
            focused = first
        }
        if !changed, mouseIsUp {
            // A window was resized by hand. Waiting for the mouse to be released avoids fighting a resize in progress.
            changed = placements.contains { !busyApps.contains($0.window.pid) && $0.window.frame.size != $0.rect.size }
        }

        if changed { arrange() }
        if revealFocused { reveal(focused) }
        if changed || revealFocused { applyScroll() }
    }

    /// Checks which windows are closed, hidden or busy. Returns true if the strip needs repacking.
    private func updateWindowStates() -> Bool {
        let wasShown = shown, wasBusy = busyApps
        busyApps = []
        order.removeAll { window in
            // Checking one window per app is enough to know the app is busy.
            if busyApps.contains(window.pid) { return false }
            switch window.state {
            case .tileable: shown.insert(window)
            case .away: shown.remove(window)
            case .notResponding: busyApps.insert(window.pid)
            case .notTileable:
                shown.remove(window)
                return true
            }
            return false
        }
        // An app that's no longer busy missed any moves made in the meantime.
        return shown != wasShown || !wasBusy.isSubset(of: busyApps)
    }

    /// Adds windows that opened without taking focus. Returns true if there were any.
    private func joinBackgroundWindows() -> Bool {
        let visible = Window.all()
        // If most of the strip isn't visible, the user is on another Space. Leave that Space's windows alone.
        guard visible.filter(shown.contains).count * 2 >= shown.count else { return false }
        let new = visible.filter { !order.contains($0) && $0.screenArea == screen }
        new.forEach(join)
        return !new.isEmpty
    }

    /// Puts a new window on the strip right after the focused one.
    private func join(_ window: Window) {
        let index = order.firstIndex(of: focused).map { $0 + 1 } ?? order.count
        order.insert(window, at: index)
        shown.insert(window)
        if !originalFrames.contains(where: { $0.window == window }) {
            originalFrames.append((window, window.frame))
        }
    }

    /// Works out every window's spot on the strip, packing each one against the windows before it:
    /// as far left as it fits, then as high as it fits. Doesn't move anything.
    private func arrange() {
        let slack: CGFloat = 10  // lets a window a few points too tall (e.g. Terminal rounding) still fit under another
        var placed: [CGRect] = []

        func spot(for size: CGSize) -> CGRect {
            // Every spot worth trying lines up with the strip's start or with an edge of a window already placed.
            let xs = Set([0] + placed.map(\.maxX)).sorted()
            let ys = Set([0] + placed.map(\.maxY)).sorted().filter { $0 == 0 || $0 + size.height <= screen.height + slack }
            for x in xs {
                for y in ys {
                    let rect = CGRect(origin: CGPoint(x: x, y: y), size: size)
                    if !placed.contains(where: { $0.insetBy(dx: 1, dy: 1).intersects(rect) }) { return rect }
                }
            }
            return CGRect(origin: CGPoint(x: xs.last!, y: 0), size: size)  // past every window: always free
        }

        placements = order.filter(shown.contains).map { window in
            var size = busyApps.contains(window.pid) ? .zero : window.frame.size
            if size == .zero, let known = placements.first(where: { $0.window == window }) {
                size = known.rect.size  // the app is too busy to say
            }
            let rect = spot(for: size)
            placed.append(rect)
            return Placement(window: window, rect: rect)
        }
        lastPositions = [:]  // windows may have been moved by hand, so check them all next time
        clampScroll()
    }

    /// Moves every window to its spot on the strip, offset by the current scroll.
    /// Animated moves slide windows there with an ease-out; unanimated moves (used while swiping) jump straight there.
    private func applyScroll(animated: Bool = true) {
        animation?.invalidate()
        let movable = placements.filter { !busyApps.contains($0.window.pid) }
        let targets: [(window: Window, end: CGPoint)] = movable.map { placement in
            var frame = placement.rect.offsetBy(dx: screen.minX - scroll, dy: screen.minY)
            // macOS won't move a window fully off-screen, so park scrolled-away windows at the edge, 1pt showing.
            if frame.maxX <= screen.minX { frame.origin.x = screen.minX - frame.width + 1 }
            if frame.minX >= screen.maxX { frame.origin.x = screen.maxX - 1 }
            return (window: placement.window, end: frame.origin)
        }
        guard animated else { return move(targets) }

        momentum?.invalidate()
        let moves = targets.map { (window: $0.window, start: $0.window.frame.origin, end: $0.end) }.filter { $0.start != $0.end }
        let startTime = Date()
        animation = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self, animationDuration] timer in
            let progress = min(1, Date().timeIntervalSince(startTime) / animationDuration)
            let eased = 1 - pow(1 - progress, 3)
            self?.move(moves.map { move in
                (move.window, CGPoint(x: move.start.x + (move.end.x - move.start.x) * eased,
                                      y: move.start.y + (move.end.y - move.start.y) * eased))
            })
            if progress == 1 { timer.invalidate() }
        }
    }

    /// Moves windows, skipping any already in place. Each app moves its windows on its own thread,
    /// so a slow app doesn't hold up the rest.
    private func move(_ moves: [(window: Window, end: CGPoint)]) {
        let byApp = Array(Dictionary(grouping: moves.filter { lastPositions[$0.window] != $0.end }, by: \.window.pid).values)
        DispatchQueue.concurrentPerform(iterations: byApp.count) { i in
            for move in byApp[i] { move.window.move(to: move.end) }
        }
        for move in byApp.joined() { lastPositions[move.window] = move.end }
    }

    /// Scrolls just far enough to show the whole window.
    private func reveal(_ window: Window) {
        guard let rect = placements.first(where: { $0.window == window })?.rect else { return }
        let before = scroll
        if window != centered { centered = nil }
        scroll = min(scroll, rect.minX)
        scroll = max(scroll, rect.maxX - screen.width)
        clampScroll(from: before)
    }

    /// Scrolls so the window sits in the middle of the screen, leaving empty space beside the strip if it has to.
    private func center(_ window: Window) {
        guard let scroll = centeredScroll(for: window) else { return }
        centered = window
        self.scroll = scroll
    }

    /// The scroll that puts the window in the middle of the screen.
    private func centeredScroll(for window: Window) -> CGFloat? {
        placements.first(where: { $0.window == window }).map { $0.rect.midX - screen.width / 2 }
    }

    /// Keeps the strip on screen. A strip wider than the screen scrolls between its two ends.
    /// A narrower one stays packed together but can slide anywhere between the screen's left and right edges
    /// (a negative scroll shifts it right).
    /// Two exceptions let it go further: a centered window stays centered, and when the scroll is already past
    /// those limits (`previous`), it may move back toward them but not further out.
    private func clampScroll(from previous: CGFloat? = nil) {
        let stripWidth = placements.map(\.rect.maxX).max() ?? 0
        let overflow = stripWidth - screen.width
        var low = min(0, overflow), high = max(0, overflow)
        for allowed in [previous, centered.flatMap(centeredScroll)].compactMap({ $0 }) {
            low = min(low, allowed)
            high = max(high, allowed)
        }
        scroll = max(low, min(scroll, high))
    }

    /// The nearest window in a direction that lines up with this one (shares some height for left/right, some width for up/down).
    private func neighbor(of window: Window, toward direction: Direction) -> Window? {
        guard let from = placements.first(where: { $0.window == window })?.rect else { return nil }
        let candidates: [(window: Window, distance: CGFloat)] = placements.compactMap { placement in
            let to = placement.rect
            let sharesRows = to.minY < from.maxY && to.maxY > from.minY
            let sharesColumns = to.minX < from.maxX && to.maxX > from.minX
            switch direction {
            case .left where sharesRows && to.maxX <= from.minX + 1: return (placement.window, from.minX - to.maxX)
            case .right where sharesRows && to.minX >= from.maxX - 1: return (placement.window, to.minX - from.maxX)
            case .up where sharesColumns && to.maxY <= from.minY + 1: return (placement.window, from.minY - to.maxY)
            case .down where sharesColumns && to.minY >= from.maxY - 1: return (placement.window, to.minY - from.maxY)
            default: return nil
            }
        }
        return candidates.filter { $0.window != window }.min { $0.distance < $1.distance }?.window
    }
}
