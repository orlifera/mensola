import Carbon.HIToolbox

/// Control + Option + M, from anywhere. Needs no permission.
final class HotKey {
    private var key: EventHotKeyRef?, handler: EventHandlerRef?
    private let action: @MainActor () -> Void
    init(_ action: @escaping @MainActor () -> Void) {
        self.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, me in
            let k = Unmanaged<HotKey>.fromOpaque(me!).takeUnretainedValue(); MainActor.assumeIsolated { k.action() }; return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
        let r = RegisterEventHotKey(UInt32(kVK_ANSI_M), UInt32(controlKey | optionKey), EventHotKeyID(signature: 0x4D4E534C, id: 1), GetApplicationEventTarget(), 0, &key)
        if r != noErr { NSLog("Mensola: the shortcut is taken (%d)", r) }
    }
}
