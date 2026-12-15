import Foundation
import Testing
@testable import JustClipDomain

@Suite("Page title and preview")
struct PageTitleTests {
    @Test("Title is the first non-empty line without syntax")
    func title() {
        let page = Page(body: "\n\n# Grocery run\n- [ ] eggs")
        #expect(page.title == "Grocery run")
        #expect(page.preview == "eggs")
    }

    @Test("Blank pages use the placeholder")
    func placeholder() {
        #expect(Page(body: "  \n ").title == PageTitle.placeholder)
        #expect(Page(body: "  \n ").isBlank)
    }

    @Test("Drawings never become the title or preview")
    func drawingsSkipped() {
        let body = DrawingReference.markdown(for: UUID()) + "\nSketches\n" + DrawingReference.markdown(for: UUID()) + "\nnotes"
        let page = Page(body: body)
        #expect(page.title == "Sketches")
        #expect(page.preview == "notes")
    }
}

@Suite("PageOrdering")
struct PageOrderingTests {
    @Test func appendAfterLast() {
        #expect(PageOrdering.key(after: nil) == PageOrdering.step)
        #expect(PageOrdering.key(after: 2048) == 3072)
    }

    @Test func between() {
        #expect(PageOrdering.key(between: 1024, and: 2048) == 1536)
        #expect(PageOrdering.key(between: nil, and: 1024) == 0)
        #expect(PageOrdering.key(between: 1024, and: nil) == 2048)
    }

    @Test("Repeated inserts at the same spot eventually ask for a rebalance")
    func rebalance() {
        var lower = 1024.0
        let upper = 2048.0
        for _ in 0..<40 { lower = PageOrdering.key(between: lower, and: upper) }
        #expect(PageOrdering.needsRebalance([lower, upper]))
        #expect(PageOrdering.rebalanced(count: 3) == [1024, 2048, 3072])
        #expect(PageOrdering.rebalanced(count: 0).isEmpty)
    }
}

@Suite("ClipInsertion")
struct ClipInsertionTests {
    @Test func bottom() {
        #expect(ClipInsertion.inserting("eggs", into: "Groceries\nmilk\n", at: .bottom) == "Groceries\nmilk\neggs")
    }

    @Test("Top inserts below the title so the title doesn't change")
    func topKeepsTitle() {
        #expect(ClipInsertion.inserting("eggs", into: "Groceries\nmilk", at: .top) == "Groceries\neggs\nmilk")
        #expect(ClipInsertion.inserting("eggs", into: "Groceries", at: .top) == "Groceries\neggs")
    }

    @Test func emptyPageAndEmptyClip() {
        #expect(ClipInsertion.inserting("first", into: "", at: .top) == "first")
        #expect(ClipInsertion.inserting("   ", into: "keep", at: .bottom) == "keep")
    }
}

@Suite("DrawingReference")
struct DrawingReferenceTests {
    @Test func roundTrip() {
        let id = UUID()
        #expect(DrawingReference.drawingID(in: DrawingReference.markdown(for: id)) == id)
        #expect(DrawingReference.drawingID(in: "![photo](https://x.y/a.png)") == nil)
    }

    @Test func allIDsInOrder() {
        let ids = [UUID(), UUID()]
        let body = "a\n" + ids.map(DrawingReference.markdown(for:)).joined(separator: "\ntext\n")
        #expect(DrawingReference.drawingIDs(in: body) == ids)
    }
}
