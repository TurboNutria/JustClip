import Foundation
import Testing
@testable import JustClipDomain

@Suite("WidgetPage")
struct WidgetPageTests {
    @Test("Lines read like the page: no markdown, the title on its own, kinds kept")
    func lines() {
        let drawing = DrawingReference.markdown(for: UUID())
        let page = Page(body: "# Groceries\n\n- [ ] **Oat** milk\n- [x] Beans\n- bread\n> note\nPlain\n\(drawing)")
        let widget = WidgetPage(page: page)
        #expect(widget.title == "Groceries")
        #expect(widget.lines == [
            .init(kind: .checkbox(isChecked: false), text: "Oat milk"),
            .init(kind: .checkbox(isChecked: true), text: "Beans"),
            .init(kind: .bullet, text: "bread"),
            .init(kind: .quote, text: "note"),
            .init(kind: .text, text: "Plain"),
            .init(kind: .attachment, text: "Drawing"),
        ])
        #expect(widget.preview == "Oat milk")
    }

    @Test("At most a dozen lines are kept")
    func limit() {
        let body = (0...30).map { "Line \($0)" }.joined(separator: "\n")
        #expect(WidgetPage(page: Page(body: body)).lines.count == WidgetPage.maxLines)
    }

    @Test("The snapshot leaves out blank pages and puts the latest edit first")
    func snapshot() {
        let old = Page(body: "Old", modifiedAt: Date(timeIntervalSince1970: 1))
        let new = Page(body: "New", modifiedAt: Date(timeIntervalSince1970: 2))
        let blank = Page(body: "  ", modifiedAt: Date(timeIntervalSince1970: 3))
        #expect(WidgetPages.snapshot(of: [old, new, blank]).map(\.title) == ["New", "Old"])
    }
}
