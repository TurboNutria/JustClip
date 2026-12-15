import Foundation
import JustClipDomain
import Testing
@testable import JustClipPresentation

@MainActor
@Suite("AppSettings")
struct AppSettingsTests {
    let defaults = UserDefaults(suiteName: "AppSettingsTests-\(UUID().uuidString)")!

    @Test("Starts with ⌃⌥J, saves a new shortcut, and reads it back")
    func persistence() {
        let settings = AppSettings(defaults: defaults)
        #expect(settings.quickAddShortcut == .quickAddDefault)

        let combo = HotKeyCombo(keyCode: 0x31, modifiers: [.option, .command])
        #expect(settings.setQuickAddShortcut(combo))
        #expect(AppSettings(defaults: defaults).quickAddShortcut == combo)
    }

    @Test("Shortcuts without control, option or command are refused")
    func refusesUnsafe() {
        let settings = AppSettings(defaults: defaults)
        #expect(!settings.setQuickAddShortcut(HotKeyCombo(keyCode: 0x26, modifiers: [.shift])))
        #expect(settings.quickAddShortcut == .quickAddDefault)
    }

    @Test("Reset goes back to ⌃⌥J")
    func reset() {
        let settings = AppSettings(defaults: defaults)
        settings.setQuickAddShortcut(HotKeyCombo(keyCode: 0x31, modifiers: [.command]))
        #expect(!settings.isDefaultShortcut)
        settings.resetQuickAddShortcut()
        #expect(settings.isDefaultShortcut)
        #expect(AppSettings(defaults: defaults).isDefaultShortcut)
    }
}
