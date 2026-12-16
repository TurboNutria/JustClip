import Foundation
import Testing
@testable import JustClipDomain

@Suite("MarkdownFormatter")
struct MarkdownFormatterTests {
    @Test("Add Link replaces the selection and puts the caret after the link")
    func addLink() throws {
        let command = try #require(FormatCommand.webLink(label: "Site", address: "example.com/a(b)"))
        let result = MarkdownFormatter.apply(command, to: "🌐 Site!", selection: NSRange(location: 3, length: 4))
        #expect(result.text == "🌐 [Site](https://example.com/a(b%29)!")
        #expect(result.selection == NSRange(location: result.text.utf16.count - 1, length: 0))
        #expect(MarkdownParser.plainText(of: result.text) == "🌐 Site!")
    }

    @Test("Add Link defaults to the address and rejects invalid input")
    func linkAddress() {
        #expect(FormatCommand.webLink(label: "", address: " example.com ") ==
                .link(label: "example.com", destination: "https://example.com"))
        #expect(FormatCommand.webLink(label: "", address: "https://") == nil)
        #expect(FormatCommand.webLink(label: "", address: "file:///example") == nil)
    }

    @Test("Heading toggles on and off, keeping the cursor on the same character")
    func heading() {
        let on = MarkdownFormatter.apply(.heading, to: "a\nTitle", selection: NSRange(location: 4, length: 0))
        #expect(on.text == "a\n# Title")
        #expect(on.selection.location == 6)

        let off = MarkdownFormatter.apply(.heading, to: on.text, selection: on.selection)
        #expect(off.text == "a\nTitle")
        #expect(off.selection.location == 4)
    }

    @Test("Checkbox replaces a bullet instead of stacking")
    func checkboxReplacesBullet() {
        let result = MarkdownFormatter.apply(.checkbox, to: "- eggs", selection: NSRange(location: 3, length: 0))
        #expect(result.text == "- [ ] eggs")
    }

    @Test("Bold wraps the selection, and unwraps it when applied again")
    func bold() {
        let on = MarkdownFormatter.apply(.bold, to: "a word here", selection: NSRange(location: 2, length: 4))
        #expect(on.text == "a **word** here")
        #expect(on.selection == NSRange(location: 4, length: 4))

        let off = MarkdownFormatter.apply(.bold, to: on.text, selection: on.selection)
        #expect(off.text == "a word here")
        #expect(off.selection == NSRange(location: 2, length: 4))
    }

    @Test func toggleCheckbox() {
        let text = "List\n- [ ] eggs\n  - [x] milk"
        let checked = MarkdownFormatter.toggleCheckbox(in: text, at: 8)
        #expect(checked == "List\n- [x] eggs\n  - [x] milk")
        #expect(MarkdownFormatter.toggleCheckbox(in: checked, at: 20) == "List\n- [x] eggs\n  - [ ] milk")
        #expect(MarkdownFormatter.toggleCheckbox(in: text, at: 1) == text)
    }
}
