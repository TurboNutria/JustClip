import Foundation
import JustClipDomain
import Testing
@testable import JustClipPresentation

@MainActor
@Suite("PageListViewModel")
struct PageListViewModelTests {
    @Test("First launch opens on an unsaved draft")
    func firstLaunch() throws {
        let repository = InMemoryPageRepository()
        let viewModel = PageListViewModel(repository: repository)
        viewModel.launch()

        let selection = try #require(viewModel.selection)
        #expect(viewModel.isDraft(selection))
        #expect(viewModel.pages.count == 1)
        #expect(try repository.pages().isEmpty)
    }

    @Test("Later launches open the most recently edited page")
    func reopensLastEdited() {
        let old = Page(body: "old", sortKey: 1, modifiedAt: .distantPast)
        let recent = Page(body: "recent", sortKey: 2, modifiedAt: .now)
        let viewModel = PageListViewModel(repository: InMemoryPageRepository(pages: [recent, old]))
        viewModel.launch()
        #expect(viewModel.selection == recent.id)
    }

    @Test("Pressing + twice doesn't create two drafts")
    func singleDraft() {
        let viewModel = PageListViewModel(repository: InMemoryPageRepository())
        let first = viewModel.createPage()
        let second = viewModel.createPage()
        #expect(first == second)
        #expect(viewModel.pages.count == 1)
    }

    @Test("A draft becomes a normal page once it's saved")
    func draftPromotion() throws {
        let repository = InMemoryPageRepository()
        let viewModel = PageListViewModel(repository: repository)
        let id = viewModel.createPage()
        var page = try #require(viewModel.page(id: id))
        page.body = "Typed"
        try repository.save(page)
        viewModel.reload()

        #expect(!viewModel.isDraft(id))
        #expect(viewModel.pages.map(\.title) == ["Typed"])
    }

    @Test("Moving a page rewrites only that page's sort key")
    func move() throws {
        let pages = [
            Page(body: "A", sortKey: 1024),
            Page(body: "B", sortKey: 2048),
            Page(body: "C", sortKey: 3072),
        ]
        let repository = InMemoryPageRepository(pages: pages)
        let viewModel = PageListViewModel(repository: repository)
        viewModel.reload()

        viewModel.move(fromOffsets: [2], toOffset: 0)

        #expect(viewModel.pages.map(\.body) == ["C", "A", "B"])
        #expect(try repository.page(id: pages[0].id)?.sortKey == 1024)
        #expect(try repository.page(id: pages[1].id)?.sortKey == 2048)
    }

    @Test("Deleting the selected page clears the selection")
    func delete() {
        let page = Page(body: "Bye")
        let viewModel = PageListViewModel(repository: InMemoryPageRepository(pages: [page]))
        viewModel.launch()
        viewModel.delete(ids: [page.id])
        #expect(viewModel.pages.isEmpty)
        #expect(viewModel.selection == nil)
    }
}
