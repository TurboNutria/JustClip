#if os(macOS)
import AppKit
import JustClipDomain
import JustClipPresentation
import ServiceManagement
import SwiftUI

/// The Mac Settings window (⌘,): the quick-add shortcut and opening at login.
struct MacSettingsView: View {
    @Bindable var settings: AppSettings
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginNeedsApproval = SMAppService.mainApp.status == .requiresApproval
    @State private var loginError: String?

    var body: some View {
        Form {
            ThemePicker()
            Section {
                LabeledContent("Quick add") {
                    HStack {
                        ShortcutRecorder(settings: settings)
                        if !settings.isDefaultShortcut {
                            Button("Reset") { settings.resetQuickAddShortcut() }
                        }
                    }
                }
                if !settings.isShortcutAvailable {
                    Label("Another app is using this shortcut. Pick a different one.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                        .font(.callout)
                }
            } footer: {
                Text("Opens quick add from any app.")
            }

            Section {
                Toggle("Open ScratchClip at login", isOn: Binding(
                    get: { opensAtLogin },
                    set: { setOpensAtLogin($0) }
                ))
                if loginNeedsApproval {
                    HStack {
                        Text("Allow ScratchClip in Login Items to finish.")
                            .foregroundStyle(.secondary)
                        Button("Open Login Items…") { SMAppService.openSystemSettingsLoginItems() }
                    }
                    .font(.callout)
                }
                if let loginError {
                    Text(loginError).foregroundStyle(.red).font(.callout)
                }
            } footer: {
                Text("Keeps the menu bar icon and the shortcut ready after you restart.")
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize()
    }

    private func setOpensAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginError = nil
        } catch {
            loginError = error.localizedDescription
        }
        let status = SMAppService.mainApp.status
        opensAtLogin = status == .enabled
        loginNeedsApproval = status == .requiresApproval
    }
}

/// Click, then press the new shortcut. Escape cancels.
private struct ShortcutRecorder: View {
    @Bindable var settings: AppSettings
    @State private var monitor: Any?
    @State private var hint: String?

    private var isRecording: Bool { settings.isRecordingShortcut }

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            Button {
                isRecording ? stop() : start()
            } label: {
                Text(isRecording ? String(localized: "Type shortcut…") : KeyName.display(settings.quickAddShortcut))
                    .font(.body.monospaced())
                    .frame(minWidth: 110)
            }
            .buttonStyle(.bordered)
            .tint(isRecording ? .accentColor : nil)

            if let hint {
                Text(hint).font(.caption).foregroundStyle(.secondary)
            }
        }
        .onDisappear { stop() }
    }

    private func start() {
        hint = String(localized: "Include ⌘, ⌃ or ⌥")
        settings.isRecordingShortcut = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            handle(event) ? nil : event
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        hint = nil
        if settings.isRecordingShortcut { settings.isRecordingShortcut = false }
    }

    /// Returns true when the event was used (so it doesn't type anywhere).
    private func handle(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if event.keyCode == 53 /* Escape */ && flags.isEmpty {
            stop()
            return true
        }
        var modifiers: HotKeyCombo.Modifiers = []
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.command) { modifiers.insert(.command) }
        let combo = HotKeyCombo(keyCode: Int(event.keyCode), modifiers: modifiers)
        guard settings.setQuickAddShortcut(combo) else {
            hint = String(localized: "\(KeyName.display(combo)) needs ⌘, ⌃ or ⌥")
            return true
        }
        stop()
        return true
    }
}
#endif
