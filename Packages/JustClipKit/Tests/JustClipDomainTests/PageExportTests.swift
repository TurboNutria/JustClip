import Foundation
import Testing
import JustClipDomain

struct PageExportTests {
    @Test func formats() {
        let text = "# **Résumé**\n\n- [x] [📎](https://example.org)\n"
        #expect(PageExport.markdown.contents(text: text, title: "") == text)
        #expect(PageExport.plain.contents(text: text, title: "") == "Résumé\n\n☑ 📎 (https://example.org)\n")
        let html = PageExport.html.contents(text: text, title: "A & B")
        #expect(html.contains("<title>A &amp; B</title>"))
        #expect(html.contains("<h1><strong>Résumé</strong></h1>"))
        #expect(html.contains("☑ <a href=\"https://example.org\">📎</a>"))
    }

    @Test func escapesHTML() {
        let html = PageExport.html.contents(text: "<script> [x](javascript:bad) `&`", title: "</title>")
        #expect(html.contains("&lt;script&gt; x <code>&amp;</code>"))
        #expect(!html.contains("javascript:"))
    }

    @Test func embeddedDrawings() {
        let id = UUID()
        let reference = DrawingReference.markdown(for: id)
        let text = "Before\n\(reference)\nAfter"
        let images = [id: Data([0x89, 0x50, 0x4e, 0x47])]
        let html = PageExport.html.contents(text: text, title: "", drawingPNGs: images)
        #expect(html.contains("""
        <div>Before</div>
        <div><img alt="Drawing" src="data:image/png;base64,iVBORw=="></div>
        <div>After</div>
        """))
        #expect(!html.contains("justclip://"))
        #expect(PageExport.html.contents(text: text, title: "").contains("[Drawing]"))
        #expect(PageExport.plain.contents(text: text, title: "", drawingPNGs: images) == "Before\n[Drawing]\nAfter")
        #expect(PageExport.markdown.contents(text: text, title: "", drawingPNGs: images) == text)
    }

    @Test func filenames() {
        #expect(PageExport.markdown.filename(title: "A/B") == "A-B.md")
        #expect(PageExport.plain.filename(title: "..") == "ScratchClip.txt")
        #expect(PageExport.html.filename(title: String(repeating: "📎", count: 100)).utf8.count < 256)
    }
}
