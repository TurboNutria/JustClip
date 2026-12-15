import Foundation
import Testing
@testable import JustClipDomain

@Suite("HotKeyCombo")
struct HotKeyComboTests {
    @Test("A global shortcut needs control, option or command")
    func allowed() {
        #expect(HotKeyCombo(keyCode: 0x26, modifiers: [.control, .option]).isAllowedGlobally)
        #expect(HotKeyCombo(keyCode: 0x31, modifiers: [.command, .shift]).isAllowedGlobally)
        #expect(!HotKeyCombo(keyCode: 0x26, modifiers: [.shift]).isAllowedGlobally)
        #expect(!HotKeyCombo(keyCode: 0x26, modifiers: []).isAllowedGlobally)
    }

    @Test("Modifier symbols follow Apple's order")
    func symbols() {
        let combo = HotKeyCombo(keyCode: 0x26, modifiers: [.command, .shift, .option, .control])
        #expect(combo.modifierSymbols == "⌃⌥⇧⌘")
        #expect(HotKeyCombo.quickAddDefault.modifierSymbols == "⌃⌥")
    }

    @Test("Round-trips through JSON")
    func codable() throws {
        let combo = HotKeyCombo(keyCode: 0x31, modifiers: [.option, .command])
        let decoded = try JSONDecoder().decode(HotKeyCombo.self, from: JSONEncoder().encode(combo))
        #expect(decoded == combo)
    }
}
