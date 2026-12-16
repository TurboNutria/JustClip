import Foundation
import Testing
@testable import JustClipDomain

@MainActor
@Suite("ClipAdding")
struct ClipAddingTests {
    @Test("A clip goes into its page at the chosen position")
    func existingPage() throws {
        let page = Page(body: "Groceries\nmilk", sortKey: 1)
        let repository = InMemoryPageRepository(pages: [page])
        let now = Date(timeIntervalSince1970: 5_000)

        let saved = try #require(try ClipAdding.add("  eggs \n", toPage: page.id, at: .top, repository: repository, now: now))
        #expect(saved.id == page.id)
        #expect(try repository.page(id: page.id)?.body == "Groceries\neggs\nmilk")
        #expect(saved.modifiedAt == now)
    }

    @Test("No page, or a deleted one, starts a new page at the end")
    func newPage() throws {
        let repository = InMemoryPageRepository(pages: [Page(body: "Existing", sortKey: 1024)])
        try ClipAdding.add("Fresh idea", toPage: nil, repository: repository)
        try ClipAdding.add("Orphan", toPage: UUID(), repository: repository)
        #expect(try repository.pages().map(\.title) == ["Existing", "Fresh idea", "Orphan"])
    }

    @Test("Whitespace isn't added")
    func blank() throws {
        let repository = InMemoryPageRepository()
        #expect(try ClipAdding.add(" \n ", toPage: nil, repository: repository) == nil)
        #expect(try repository.pages().isEmpty)
    }
}
