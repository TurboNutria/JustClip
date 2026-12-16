import Foundation
import JustClipDomain
import SwiftData
import Testing
@testable import JustClipData

@MainActor
@Suite("SwiftDataPageRepository")
struct SwiftDataPageRepositoryTests {
    let container: ModelContainer
    let repository: SwiftDataPageRepository

    init() throws {
        container = try JustClipStore.makeContainer(sync: .localOnly, inMemory: true)
        repository = SwiftDataPageRepository(container: container)
    }

    @Test("Saving inserts, then updates in place")
    func upsert() throws {
        var page = Page(body: "One", sortKey: 2048)
        try repository.save(page)
        page.body = "One, edited"
        try repository.save(page)

        let pages = try repository.pages()
        #expect(pages.count == 1)
        #expect(pages.first?.body == "One, edited")
    }

    @Test("A page's colour is stored, and nil stays automatic")
    func colour() throws {
        try repository.save(Page(body: "Coloured", sortKey: 1, color: .red))
        try repository.save(Page(body: "Automatic", sortKey: 2))
        #expect(try repository.pages().map(\.color) == [.red, nil])
    }

    @Test("Pinning is stored and can be undone")
    func pinned() throws {
        var page = Page(body: "Pinned", sortKey: 1, isPinned: true)
        try repository.save(page)
        #expect(try repository.page(id: page.id)?.isPinned == true)
        page.isPinned = false
        try repository.save(page)
        #expect(try repository.page(id: page.id)?.isPinned == false)
    }

    @Test("Pages come back sorted by sort key")
    func sorted() throws {
        try repository.save(Page(body: "B", sortKey: 2048))
        try repository.save(Page(body: "A", sortKey: 1024))
        #expect(try repository.pages().map(\.body) == ["A", "B"])
    }

    @Test("Drawings belong to a page and are deleted with it")
    func drawingsCascade() throws {
        let page = Page(body: "Sketches")
        try repository.save(page)
        let drawing = Drawing(pageID: page.id, strokeData: Data([1, 2, 3]))
        try repository.save(drawing)
        #expect(try repository.drawing(id: drawing.id)?.strokeData == Data([1, 2, 3]))

        try repository.deletePage(id: page.id)
        #expect(try repository.drawing(id: drawing.id) == nil)
    }

    @Test("Drawing summaries list each drawing with its page and date")
    func summaries() throws {
        let page = Page(body: "Sketches")
        try repository.save(page)
        let drawing = Drawing(pageID: page.id, strokeData: Data([9]), modifiedAt: Date(timeIntervalSince1970: 42))
        try repository.save(drawing)

        let summaries = try repository.drawingSummaries()
        #expect(summaries == [DrawingSummary(id: drawing.id, pageID: page.id, modifiedAt: drawing.modifiedAt)])
    }

    @Test("Images are stored with their page and deleted with it")
    func images() throws {
        let page = Page(body: "Photos")
        try repository.save(page)
        let image = PageImage(pageID: page.id, data: Data([9, 9]), pixelWidth: 4, pixelHeight: 3)
        try repository.save(image)
        #expect(try repository.image(id: image.id)?.data == Data([9, 9]))
        #expect(try repository.imageSummaries().map(\.id) == [image.id])

        try repository.deletePage(id: page.id)
        #expect(try repository.image(id: image.id) == nil)
    }

    @Test("A drawing for an unknown page is rejected")
    func orphanDrawing() {
        let pageID = UUID()
        #expect(throws: RepositoryError.pageNotFound(pageID)) {
            try repository.save(Drawing(pageID: pageID))
        }
    }
}
