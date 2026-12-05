import Foundation

/// Reports four-finger horizontal movement on the trackpad.
/// macOS has no public API for this, so it reads raw touches from Apple's private MultitouchSupport framework,
/// the same way apps like BetterTouchTool do.
enum FourFingerSwipe {
    /// Called on the main thread with the fingers' horizontal movement, as a fraction of the trackpad's width.
    private static var onMove: ((CGFloat) -> Void)?
    /// Called on the main thread when the fingers lift.
    private static var onEnd: (() -> Void)?
    private static var lastX: Float?  // average finger position in the previous frame, while four fingers are down

    private typealias ContactCallback = @convention(c) (UnsafeMutableRawPointer?, UnsafeRawPointer?, Int32, Double, Int32) -> Int32
    private typealias CreateList = @convention(c) () -> Unmanaged<CFArray>
    private typealias Register = @convention(c) (UnsafeRawPointer?, ContactCallback) -> Void
    private typealias Start = @convention(c) (UnsafeRawPointer?, Int32) -> Void

    static func start(onMove: @escaping (CGFloat) -> Void, onEnd: @escaping () -> Void) {
        self.onMove = onMove
        self.onEnd = onEnd
        guard let framework = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW),
              let createList = dlsym(framework, "MTDeviceCreateList"),
              let register = dlsym(framework, "MTRegisterContactFrameCallback"),
              let start = dlsym(framework, "MTDeviceStart") else { return }

        let devices = unsafeBitCast(createList, to: CreateList.self)().takeRetainedValue()
        for i in 0..<CFArrayGetCount(devices) {
            let device = CFArrayGetValueAtIndex(devices, i)
            unsafeBitCast(register, to: Register.self)(device, handleTouches)
            unsafeBitCast(start, to: Start.self)(device, 0)
        }
    }

    /// Runs on a background thread for every frame of touch data.
    private static let handleTouches: ContactCallback = { _, touches, count, _, _ in
        // Each touch is a 96-byte record: its state is at byte 20 and its x position (0 to 1) at byte 32.
        var xs: [Float] = []
        for i in 0..<Int(count) {
            let touch = touches! + i * 96
            let state = touch.load(fromByteOffset: 20, as: Int32.self)
            if state == 3 || state == 4 {  // finger touching the trackpad
                xs.append(touch.load(fromByteOffset: 32, as: Float.self))
            }
        }
        guard xs.count == 4 else {
            if lastX != nil { DispatchQueue.main.async { onEnd?() } }
            lastX = nil
            return 0
        }
        let x = xs.reduce(0, +) / 4
        if let lastX {
            let delta = CGFloat(x - lastX)
            DispatchQueue.main.async { onMove?(delta) }
        }
        lastX = x
        return 0
    }
}
