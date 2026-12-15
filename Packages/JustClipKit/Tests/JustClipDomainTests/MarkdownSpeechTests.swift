import Foundation
import Testing
@testable import JustClipDomain

@Suite("MarkdownSpeech")
struct MarkdownSpeechTests {
    let labels = MarkdownSpeech.Labels(checked: "checked", unchecked: "unchecked", drawing: "Drawing")

    @Test("Syntax is not read; checkboxes and drawings are put into words")
    func spokenText() {
        let body = """
        # Groceries
        Some **bold** and [a link](https://x.y)
        - [x] milk
        - [ ] eggs
        - coffee
        > quoted
        \(DrawingReference.markdown(for: UUID()))
        """
        #expect(MarkdownSpeech.spokenText(of: body, labels: labels) == """
        Groceries
        Some bold and a link
        checked, milk
        unchecked, eggs
        coffee
        quoted
        Drawing
        """)
    }

    @Test("Checklist items carry their state and a location on their line")
    func checklistItems() {
        let body = "List\n- [ ] eggs\n  - [X] **milk**\n- bread"
        let items = MarkdownSpeech.checklistItems(in: body)
        #expect(items.map(\.title) == ["eggs", "milk"])
        #expect(items.map(\.isChecked) == [false, true])
        // The location toggles the right line.
        let toggled = MarkdownFormatter.toggleCheckbox(in: body, at: items[0].location)
        #expect(toggled == "List\n- [x] eggs\n  - [X] **milk**\n- bread")
    }

    @Test("Blank lines stay as line breaks")
    func blankLines() {
        #expect(MarkdownSpeech.spokenText(of: "a\n\nb", labels: labels) == "a\n\nb")
    }
}
