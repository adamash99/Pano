import AppKit
import Carbon

/// Registers system-wide shortcuts and calls `onPress` with the matching action.
final class HotKeys {
    private let actions: [Action]
    private let onPress: (Action) -> Void
    /// Positions (in the bindings list) of shortcuts another app already owns, e.g. Magnet.
    private(set) var failed: Set<Int> = []

    init(_ bindings: [(keyCode: Int, modifiers: NSEvent.ModifierFlags, action: Action)], onPress: @escaping (Action) -> Void) {
        self.actions = bindings.map(\.action)
        self.onPress = onPress

        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let handler: EventHandlerUPP = { _, event, userData in
            var hotKeyID = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
            let hotKeys = Unmanaged<HotKeys>.fromOpaque(userData!).takeUnretainedValue()
            hotKeys.onPress(hotKeys.actions[Int(hotKeyID.id)])
            return noErr
        }
        InstallEventHandler(GetApplicationEventTarget(), handler, 1, &eventType,
                            Unmanaged.passUnretained(self).toOpaque(), nil)

        for (index, binding) in bindings.enumerated() {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: OSType(0x50414E4F), id: UInt32(index))  // "PANO"
            let status = RegisterEventHotKey(UInt32(binding.keyCode), Self.carbonFlags(binding.modifiers), id,
                                             GetApplicationEventTarget(), 0, &ref)
            if status != noErr { failed.insert(index) }
        }
    }

    private static func carbonFlags(_ modifiers: NSEvent.ModifierFlags) -> UInt32 {
        var flags = 0
        if modifiers.contains(.control) { flags |= controlKey }
        if modifiers.contains(.option) { flags |= optionKey }
        if modifiers.contains(.shift) { flags |= shiftKey }
        if modifiers.contains(.command) { flags |= cmdKey }
        return UInt32(flags)
    }
}
