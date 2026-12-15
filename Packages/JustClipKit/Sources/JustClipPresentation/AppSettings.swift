import Foundation
import JustClipDomain
import Observation

/// App preferences that live on this device (not synced): the quick-add shortcut.
@Observable
public final class AppSettings {
    static let shortcutKey = "quickAdd.shortcut"

    /// The global quick-add shortcut. Saved as soon as it changes.
    public var quickAddShortcut: HotKeyCombo {
        didSet { save() }
    }

    /// True while the Settings window is recording a new shortcut; the hotkey is
    /// paused meanwhile so pressing the current one doesn't open quick add.
    public var isRecordingShortcut = false

    /// False when another app already owns the shortcut. Set by whoever registers it.
    public var isShortcutAvailable = true

    @ObservationIgnored private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.shortcutKey),
           let saved = try? JSONDecoder().decode(HotKeyCombo.self, from: data),
           saved.isAllowedGlobally {
            quickAddShortcut = saved
        } else {
            quickAddShortcut = .quickAddDefault
        }
    }

    /// Sets a new shortcut if it's allowed globally. Returns whether it was accepted.
    @discardableResult
    public func setQuickAddShortcut(_ combo: HotKeyCombo) -> Bool {
        guard combo.isAllowedGlobally else { return false }
        quickAddShortcut = combo
        return true
    }

    public func resetQuickAddShortcut() {
        quickAddShortcut = .quickAddDefault
    }

    public var isDefaultShortcut: Bool {
        quickAddShortcut == .quickAddDefault
    }

    private func save() {
        if let data = try? JSONEncoder().encode(quickAddShortcut) {
            defaults.set(data, forKey: Self.shortcutKey)
        }
    }
}
