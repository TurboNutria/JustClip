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

    @Test("Pinned pages come first, in sidebar order, even when edited long ago")
    func pinnedFirst() {
        let recent = Page(body: "Recent", sortKey: 1, modifiedAt: Date(timeIntervalSince1970: 9))
        let pinB = Page(body: "Pin B", sortKey: 3, isPinned: true, modifiedAt: Date(timeIntervalSince1970: 2))
        let pinA = Page(body: "Pin A", sortKey: 2, isPinned: true, modifiedAt: Date(timeIntervalSince1970: 1))
        let snapshot = WidgetPages.snapshot(of: [recent, pinB, pinA])
        #expect(snapshot.map(\.title) == ["Pin A", "Pin B", "Recent"])
        #expect(snapshot.map(\.isPinned) == [true, true, false])
    }

    @Test("Snapshots saved before pinning still load, unpinned")
    func decodesOldSnapshot() throws {
        let page = WidgetPage(page: Page(body: "Old\nline"))
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(page)) as? [String: Any])
        json["isPinned"] = nil
        let decoded = try JSONDecoder().decode(WidgetPage.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.title == "Old")
        #expect(!decoded.isPinned)
    }
}
