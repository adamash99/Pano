import Carbon

/// Registers system-wide Control + Option shortcuts and calls `onPress` with the matching action.
final class HotKeys {
    private let actions: [Action]
    private let onPress: (Action) -> Void
    /// Key codes that couldn't be registered, usually because another app (e.g. Magnet) already owns them.
    private(set) var failedKeyCodes: [Int] = []

    init(_ bindings: [(keyCode: Int, action: Action)], onPress: @escaping (Action) -> Void) {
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
            let id = EventHotKeyID(signature: OSType(0x54494C52), id: UInt32(index))  // "TILR"
            let status = RegisterEventHotKey(UInt32(binding.keyCode), UInt32(controlKey | optionKey), id,
                                             GetApplicationEventTarget(), 0, &ref)
            if status != noErr { failedKeyCodes.append(binding.keyCode) }
        }
    }
}
