import Foundation
import Testing
@testable import JustClipDomain

@Suite("MarkdownParser")
struct MarkdownParserTests {
    @Test("Headings hide the marker and keep the level")
    func heading() throws {
        let token = try #require(MarkdownParser.parse("## Today").first)
        #expect(token.kind == .heading(level: 2))
        #expect(token.syntax == [0..<3])
        #expect(token.content == 3..<8)
    }

    @Test("Checkboxes report their state", arguments: [("- [ ] eggs", false), ("- [x] milk", true), ("  * [X] nested", true)])
    func checkbox(line: String, checked: Bool) throws {
        let token = try #require(MarkdownParser.parse(line).first)
        #expect(token.kind == .checkbox(isChecked: checked))
    }

    @Test("A plain dash line is a bullet, not a checkbox")
    func bullet() throws {
        let token = try #require(MarkdownParser.parse("- coffee").first)
        #expect(token.kind == .bullet)
        #expect(token.syntax == [0..<2])
    }

    @Test("Bold and italic on the same line")
    func inline() {
        let kinds = MarkdownParser.parse("a **bold** and *soft* word").map(\.kind)
        #expect(kinds == [.bold, .italic])
    }

    @Test("Asterisks inside code spans are literal")
    func codeIsLiteral() {
        let kinds = MarkdownParser.parse("use `**kwargs` here").map(\.kind)
        #expect(kinds == [.code])
    }

    @Test("Links hide everything but the label")
    func link() throws {
        let text = "see [docs](https://example.com) now"
        let token = try #require(MarkdownParser.parse(text).first)
        #expect(token.kind == .link(destination: "https://example.com"))
        let ns = text as NSString
        #expect(ns.substring(with: NSRange(token.content)) == "docs")
        #expect(token.syntax.map { ns.substring(with: NSRange($0)) } == ["[", "](https://example.com)"])
    }

    @Test("Ranges are offset by earlier lines and count UTF-16")
    func multiLineOffsets() throws {
        let text = "café ☕️\n# Title"
        let token = try #require(MarkdownParser.parse(text).first)
        let ns = text as NSString
        #expect(ns.substring(with: NSRange(token.content)) == "Title")
    }

    @Test("Parsing a range only returns tokens on the touched lines")
    func incremental() {
        let text = "# One\n**two**\n# Three"
        let secondLine = NSRange(location: 7, length: 1)
        #expect(MarkdownParser.parse(text, in: secondLine).map(\.kind) == [.bold])
    }

    @Test("Drawing lines are recognised")
    func drawing() throws {
        let id = UUID()
        let token = try #require(MarkdownParser.parse("before\n" + DrawingReference.markdown(for: id)).last)
        #expect(token.kind == .drawing(id: id))
    }

    @Test("plainText strips syntax", arguments: [
        ("# **Launch** ideas", "Launch ideas"),
        ("- [ ] eggs", "eggs"),
        ("[docs](https://x.y) link", "docs link"),
        ("plain", "plain"),
    ])
    func plainText(input: String, expected: String) {
        #expect(MarkdownParser.plainText(of: input) == expected)
    }
}
