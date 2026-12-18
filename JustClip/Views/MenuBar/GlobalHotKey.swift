#if os(macOS)
import Carbon.HIToolbox
import JustClipDomain
import OSLog

/// A system-wide keyboard shortcut, registered with Carbon's `RegisterEventHotKey`.
///
/// Works in the App Sandbox and needs no Accessibility permission (unlike event taps).
/// The event handler is installed once; the shortcut itself can be changed at any time
/// with ``register(_:)``. Lives for the app's lifetime (owned by ``MenuBarController``).
@MainActor
final class GlobalHotKey {
    private let action: () -> Void
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private static let log = Logger(subsystem: "dev.aurasilos.JustClip", category: "HotKey")

    init(action: @escaping () -> Void) {
        self.action = action
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, userData in
                // Carbon delivers hot key events on the main thread.
                guard let userData else { return noErr }
                let hotKey = Unmanaged<GlobalHotKey>.fromOpaque(userData).takeUnretainedValue()
                MainActor.assumeIsolated { hotKey.action() }
                return noErr
            },
            1,
            &pressed,
            Unmanaged.passUnretained(self).toOpaque(),
            &handler
        )
        if status != noErr {
            Self.log.error("Couldn't install the hot key handler: \(status)")
        }
    }

    /// Switches to `combo`. Returns false if it couldn't be registered (another app
    /// already owns it); the previous shortcut is released either way.
    @discardableResult
    func register(_ combo: HotKeyCombo) -> Bool {
        unregister()
        let id = EventHotKeyID(signature: OSType(0x4A43_6C70) /* "JClp" */, id: 1)
        let status = RegisterEventHotKey(
            UInt32(combo.keyCode),
            Self.carbonModifiers(combo.modifiers),
            id,
            GetApplicationEventTarget(),
            0,
            &hotKey
        )
        let name = KeyName.display(combo)
        guard status == noErr else {
            Self.log.error("Couldn't register \(name, privacy: .public): \(status)")
            hotKey = nil
            return false
        }
        Self.log.notice("Registered \(name, privacy: .public)")
        return true
    }

    func unregister() {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
    }

    private static func carbonModifiers(_ modifiers: HotKeyCombo.Modifiers) -> UInt32 {
        var flags = 0
        if modifiers.contains(.control) { flags |= controlKey }
        if modifiers.contains(.option) { flags |= optionKey }
        if modifiers.contains(.shift) { flags |= shiftKey }
        if modifiers.contains(.command) { flags |= cmdKey }
        return UInt32(flags)
    }
}

/// Human-readable names for shortcuts, using the current keyboard layout:
/// "⌃⌥J" on QWERTY, the right letter on AZERTY or Spanish layouts.
enum KeyName {
    static func display(_ combo: HotKeyCombo) -> String {
        combo.modifierSymbols + key(for: combo.keyCode)
    }

    static func key(for keyCode: Int) -> String {
        if let special = special[keyCode] { return special }
        return character(for: keyCode)?.uppercased() ?? "#\(keyCode)"
    }

    private static let special: [Int: String] = [
        kVK_Space: String(localized: "Space", comment: "The Space bar, as shown in a keyboard shortcut."), kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫",
        kVK_ForwardDelete: "⌦", kVK_Escape: "⎋", kVK_LeftArrow: "←", kVK_RightArrow: "→",
        kVK_UpArrow: "↑", kVK_DownArrow: "↓", kVK_Home: "↖", kVK_End: "↘",
        kVK_PageUp: "⇞", kVK_PageDown: "⇟",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
        kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
    ]

    /// The character the key types with no modifiers, on the current layout.
    private static func character(for keyCode: Int) -> String? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let layoutData = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
        var deadKeyState: UInt32 = 0
        var length = 0
        var chars = [UniChar](repeating: 0, count: 4)
        let status = layoutData.withUnsafeBytes { buffer -> OSStatus in
            guard let layout = buffer.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return -1 }
            return UCKeyTranslate(
                layout,
                UInt16(keyCode),
                UInt16(kUCKeyActionDisplay),
                0,
                UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysBit),
                &deadKeyState,
                chars.count,
                &length,
                &chars
            )
        }
        guard status == noErr, length > 0 else { return nil }
        return String(utf16CodeUnits: chars, count: length)
    }
}
#endif
