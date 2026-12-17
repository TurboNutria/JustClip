import Foundation
import Testing
@testable import JustClipDomain

struct CodeBlockTests {
    @Test func jsonRoundTrip() throws {
        let json = "{\r\n  \"📎\": [true, null, \"**literal**\", 1234567890123456789]\r\n}"
        let edit = try #require(CodeBlock.paste(json, replacing: NSRange(), in: ""))
        let text = edit.replacement
        #expect(text == "```json\n\(json)\n```")
        #expect(edit.selection.location == text.utf16.count)
        #expect(PageTitle.title(from: text) == "JSON")
        #expect(PageExport.plain.contents(text: text, title: "") == json)
        #expect(PageExport.markdown.contents(text: text, title: "") == text)
        #expect(PageSearch.searchableText(of: text).contains("**literal**"))
        #expect(ClipInsertion.inserting("next", into: text, at: .top) == text + "\nnext")
    }

    @Test func conservativeRecognition() {
        for source in ["true", "42", "[broken", "{key: value}", "notes", "```json\n[]\n```"] {
            #expect(CodeBlock.paste(source, replacing: NSRange(), in: "") == nil)
        }
        #expect(CodeBlock.paste("[]", replacing: NSRange(location: 2, length: 0), in: "Hi") == nil)
        #expect(CodeBlock.recognize(" [1, 2] ") == "json")
        #expect(CodeBlock.recognize("def run():\n    pass") == "python")
        #expect(CodeBlock.recognize("import SwiftUI") == "swift")
        #expect(CodeBlock.recognize("const a = 1") == "javascript")
        #expect(CodeBlock.recognize("SELECT * FROM notes") == "sql")
    }

    @Test func pasteIntoEmptyBlock() throws {
        let empty = MarkdownFormatter.apply(.codeBlock, to: "📎\n", selection: NSRange(location: 3, length: 0))
        let edit = try #require(CodeBlock.paste("[]", replacing: empty.selection, in: empty.text))
        #expect(edit.replacement == "```json\n[]\n```")
        let filled = (empty.text as NSString).replacingCharacters(in: edit.range, with: edit.replacement)
        #expect(CodeBlock.paste("{}", replacing: NSRange(location: 11, length: 2), in: filled) == nil)
        let result = MarkdownFormatter.apply(.codeBlock, to: filled, selection: edit.selection)
        #expect(result.text == "📎\n[]")
    }

    @Test func literalCodeAndIncrementalParsing() {
        let text = "Title\n```text\n- [ ] **literal** https://example.org\n<script>\n```\n# Heading"
        let caret = (text as NSString).range(of: "literal")
        let tokens = MarkdownParser.editorTokens(in: text, editedRange: caret)
        #expect(tokens.map(\.kind) == [.codeBlock(language: "text", isFence: false)])
        #expect(MarkdownSpeech.checklistItems(in: text).isEmpty)
        #expect(MarkdownParser.parse(text).last?.kind == .heading(level: 1))
        let html = PageExport.html.contents(text: text, title: "")
        #expect(html.contains("<pre><code class=\"language-text\">- [ ] **literal** https://example.org\n&lt;script&gt;</code></pre>"))
        #expect(html.contains("<h1>Heading</h1>"))
    }

    @Test func embeddedFences() {
        let source = "one\n```\ntwo"
        let result = MarkdownFormatter.apply(.codeBlock, to: source, selection: NSRange(location: 0, length: source.utf16.count))
        #expect(result.text.hasPrefix("````\n"))
        #expect(MarkdownFormatter.apply(.codeBlock, to: result.text, selection: result.selection).text == source)
    }
}
