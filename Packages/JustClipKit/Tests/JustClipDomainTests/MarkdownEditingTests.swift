import Foundation
import Testing
@testable import JustClipDomain

private func caret(_ location: Int) -> NSRange { NSRange(location: location, length: 0) }

@Suite("MarkdownEditing: cursor")
struct CursorSnappingTests {
    @Test("A cursor inside a heading marker moves after it")
    func headingPrefix() {
        let text = "# Title"
        #expect(MarkdownEditing.snappedSelection(caret(0), previous: caret(0), in: text) == caret(2))
        #expect(MarkdownEditing.snappedSelection(caret(1), previous: caret(0), in: text) == caret(2))
    }

    @Test("Arrowing left out of a list item goes to the end of the previous line")
    func leftArrowLeavesLine() {
        let text = "one\n- [ ] two"
        // Cursor at the start of "two" (10), arrow left lands at 9, inside "- [ ] ".
        #expect(MarkdownEditing.snappedSelection(caret(9), previous: caret(10), in: text) == caret(3))
    }

    @Test("Inline markers are skipped in the direction of travel")
    func inlineDirection() {
        let text = "a **b** c"
        // Closing ** is 5..<7.
        #expect(MarkdownEditing.snappedSelection(caret(6), previous: caret(5), in: text) == caret(7))
        #expect(MarkdownEditing.snappedSelection(caret(6), previous: caret(7), in: text) == caret(5))
    }

    @Test("The cursor jumps over a drawing line")
    func drawingLine() {
        let reference = DrawingReference.markdown(for: UUID())
        let text = "a\n" + reference + "\nb"
        let start = 2
        let end = start + reference.utf16.count
        #expect(MarkdownEditing.snappedSelection(caret(start), previous: caret(1), in: text) == caret(end + 1))
        #expect(MarkdownEditing.snappedSelection(caret(end), previous: caret(end + 1), in: text) == caret(1))
    }

    @Test("Plain text and selections are left alone")
    func untouched() {
        #expect(MarkdownEditing.snappedSelection(caret(2), previous: caret(1), in: "plain") == caret(2))
        let selection = NSRange(location: 0, length: 3)
        #expect(MarkdownEditing.snappedSelection(selection, previous: caret(0), in: "# Title") == selection)
    }
}

@Suite("MarkdownEditing: delete")
struct DeletionTests {
    @Test("Backspace on a hidden heading marker removes the whole marker")
    func headingMarker() {
        let range = MarkdownEditing.expandedDeletion(NSRange(location: 1, length: 1), in: "# Title", isBackward: true)
        #expect(range == NSRange(location: 0, length: 2))
    }

    @Test("Backspace after bold deletes the last visible letter")
    func inlineBackward() {
        // "a **bold**": closing ** is 8..<10, last letter "d" is at 7.
        let range = MarkdownEditing.expandedDeletion(NSRange(location: 9, length: 1), in: "a **bold**", isBackward: true)
        #expect(range == NSRange(location: 7, length: 1))
    }

    @Test("Backspace at the start of the line after a drawing deletes the drawing line")
    func drawingAfter() {
        let reference = DrawingReference.markdown(for: UUID())
        let text = "a\n" + reference + "\nb"
        let newline = 2 + reference.utf16.count
        let range = MarkdownEditing.expandedDeletion(NSRange(location: newline, length: 1), in: text, isBackward: true)
        #expect(range == NSRange(location: 2, length: reference.utf16.count + 1))
    }

    @Test("Ordinary characters are deleted normally")
    func ordinary() {
        let range = NSRange(location: 3, length: 1)
        #expect(MarkdownEditing.expandedDeletion(range, in: "# Title", isBackward: true) == range)
    }
}

@Suite("MarkdownEditing: Return")
struct NewlineTests {
    @Test("Return continues a checklist, unchecked")
    func continuesChecklist() throws {
        let text = "- [x] milk"
        let edit = try #require(MarkdownEditing.newlineEdit(replacing: caret(10), in: text))
        #expect(edit.replacement == "\n- [ ] ")
        #expect(edit.selection == caret(17))
    }

    @Test("Return keeps the indentation of nested bullets")
    func nestedBullet() throws {
        let edit = try #require(MarkdownEditing.newlineEdit(replacing: caret(7), in: "  - one"))
        #expect(edit.replacement == "\n  - ")
    }

    @Test("Return on an empty item ends the list")
    func endsList() throws {
        let text = "- one\n- "
        let edit = try #require(MarkdownEditing.newlineEdit(replacing: caret(8), in: text))
        #expect(edit.range == NSRange(location: 6, length: 2))
        #expect(edit.replacement.isEmpty)
        #expect(edit.selection == caret(6))
    }

    @Test("Return on headings and paragraphs is a plain newline")
    func plain() {
        #expect(MarkdownEditing.newlineEdit(replacing: caret(7), in: "# Title") == nil)
        #expect(MarkdownEditing.newlineEdit(replacing: caret(5), in: "hello") == nil)
    }
}

@Suite("TextDiff")
struct TextDiffTests {
    @Test func checkboxToggle() throws {
        let edit = try #require(TextDiff.minimalEdit(from: "List\n- [ ] eggs", to: "List\n- [x] eggs"))
        #expect(edit.range == NSRange(location: 8, length: 1))
        #expect(edit.replacement == "x")
    }

    @Test func identical() {
        #expect(TextDiff.minimalEdit(from: "same", to: "same") == nil)
    }

    @Test("Never splits an emoji")
    func surrogates() throws {
        let edit = try #require(TextDiff.minimalEdit(from: "a😀b", to: "a😃b"))
        #expect(edit.range == NSRange(location: 1, length: 2))
        #expect(edit.replacement == "😃")
    }

    @Test func insertionAndDeletion() throws {
        let insert = try #require(TextDiff.minimalEdit(from: "ac", to: "abc"))
        #expect(insert.range == NSRange(location: 1, length: 0))
        #expect(insert.replacement == "b")
        let delete = try #require(TextDiff.minimalEdit(from: "abc", to: "ac"))
        #expect(delete.range == NSRange(location: 1, length: 1))
        #expect(delete.replacement.isEmpty)
    }
}
