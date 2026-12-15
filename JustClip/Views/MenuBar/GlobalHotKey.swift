#if os(macOS)
import Carbon.HIToolbox
import OSLog

/// A system-wide keyboard shortcut, registered with Carbon's `RegisterEventHotKey`.
///
/// Works in the App Sandbox and needs no Accessibility permission (unlike event taps).
/// Lives for the app's lifetime; there's one instance, owned by ``MenuBarController``.
@MainActor
final class GlobalHotKey {
    struct Shortcut {
        let keyCode: UInt32
        let modifiers: UInt32
        let displayName: String

        /// ⌃⌥J ("J" for JustClip). Not ⌃⌥Space: macOS uses that to switch input
        /// sources when more than one is set up, and the system takes it first.
        static let quickAdd = Shortcut(
            keyCode: UInt32(kVK_ANSI_J),
            modifiers: UInt32(controlKey | optionKey),
            displayName: "⌃⌥J"
        )
    }

    private let action: () -> Void
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private static let log = Logger(subsystem: "dev.aurasilos.JustClip", category: "HotKey")

    /// Nil if the shortcut couldn't be registered (another app already owns it).
    init?(_ shortcut: Shortcut, action: @escaping () -> Void) {
        self.action = action

        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installStatus = InstallEventHandler(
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

        let id = EventHotKeyID(signature: OSType(0x4A43_6C70) /* "JClp" */, id: 1)
        let registerStatus = RegisterEventHotKey(
            shortcut.keyCode,
            shortcut.modifiers,
            id,
            GetApplicationEventTarget(),
            0,
            &hotKey
        )

        guard installStatus == noErr, registerStatus == noErr else {
            Self.log.error("Couldn't register \(shortcut.displayName, privacy: .public): install \(installStatus), register \(registerStatus)")
            if let handler { RemoveEventHandler(handler) }
            return nil
        }
        Self.log.notice("Registered \(shortcut.displayName, privacy: .public)")
    }
}
#endif
