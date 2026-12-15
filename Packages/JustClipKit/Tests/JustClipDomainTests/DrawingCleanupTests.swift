import Foundation
import Testing
@testable import JustClipDomain

@Suite("DrawingCleanup")
struct DrawingCleanupTests {
    let now = Date(timeIntervalSinceReferenceDate: 1_000_000_000)
    var longAgo: Date { now.addingTimeInterval(-DrawingCleanup.gracePeriod - 60) }
    var recently: Date { now.addingTimeInterval(-60) }

    @Test("A drawing still referenced by its page is kept")
    func referenced() {
        let id = UUID()
        let page = Page(body: DrawingReference.markdown(for: id), modifiedAt: longAgo)
        let drawing = DrawingSummary(id: id, pageID: page.id, modifiedAt: longAgo)
        #expect(DrawingCleanup.orphanedDrawingIDs(pages: [page], drawings: [drawing], now: now).isEmpty)
    }

    @Test("An unreferenced drawing is removed once the page and drawing have rested")
    func orphanAfterGracePeriod() {
        let page = Page(body: "line removed", modifiedAt: longAgo)
        let drawing = DrawingSummary(id: UUID(), pageID: page.id, modifiedAt: longAgo)
        #expect(DrawingCleanup.orphanedDrawingIDs(pages: [page], drawings: [drawing], now: now) == [drawing.id])
    }

    @Test("A recently edited page keeps its unreferenced drawings, so undo still works")
    func recentPageEdit() {
        let page = Page(body: "line just deleted", modifiedAt: recently)
        let drawing = DrawingSummary(id: UUID(), pageID: page.id, modifiedAt: longAgo)
        #expect(DrawingCleanup.orphanedDrawingIDs(pages: [page], drawings: [drawing], now: now).isEmpty)
    }

    @Test("A recently edited drawing is kept even if no page references it yet")
    func recentDrawingEdit() {
        let page = Page(body: "", modifiedAt: longAgo)
        let drawing = DrawingSummary(id: UUID(), pageID: page.id, modifiedAt: recently)
        #expect(DrawingCleanup.orphanedDrawingIDs(pages: [page], drawings: [drawing], now: now).isEmpty)
    }

    @Test("A drawing pasted into another page is kept")
    func referencedFromAnotherPage() {
        let id = UUID()
        let owner = Page(body: "cut from here", modifiedAt: longAgo)
        let other = Page(body: "pasted\n" + DrawingReference.markdown(for: id), modifiedAt: longAgo)
        let drawing = DrawingSummary(id: id, pageID: owner.id, modifiedAt: longAgo)
        #expect(DrawingCleanup.orphanedDrawingIDs(pages: [owner, other], drawings: [drawing], now: now).isEmpty)
    }

    @Test("run deletes orphans from the repository and reports how many")
    @MainActor
    func run() throws {
        let kept = Drawing(pageID: UUID())
        let page = Page(id: kept.pageID, body: "Sketch\n" + DrawingReference.markdown(for: kept.id), modifiedAt: longAgo)
        let orphan = Drawing(pageID: page.id, modifiedAt: longAgo)
        let repository = InMemoryPageRepository(pages: [page])
        try repository.save(Drawing(id: kept.id, pageID: page.id, modifiedAt: longAgo))
        try repository.save(orphan)
        // Saving above touched the page's drawings but not the page itself.

        #expect(try DrawingCleanup.run(using: repository, now: now) == 1)
        #expect(try repository.drawing(id: orphan.id) == nil)
        #expect(try repository.drawing(id: kept.id) != nil)
    }
}
