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

    @Test("New pages take the next colour, and a picked colour is saved")
    func colours() throws {
        let first = Page(body: "One", sortKey: 1024, color: .purple)
        let repository = InMemoryPageRepository(pages: [first])
        let viewModel = PageListViewModel(repository: repository)
        viewModel.reload()
        #expect(viewModel.nextColor == .green)

        let id = viewModel.createPage()
        #expect(viewModel.page(id: id)?.color == .green)

        viewModel.setColor(.teal, for: first.id)
        #expect(try repository.page(id: first.id)?.color == .teal)
        #expect(try repository.page(id: first.id)?.modifiedAt == first.modifiedAt)
    }

    @Test("An open editor keeps a colour picked in the sidebar, even while typing")
    func editorKeepsColour() async throws {
        let page = Page(body: "Notes", color: .orange)
        let repository = InMemoryPageRepository(pages: [page])
        let editor = EditorViewModel(page: page, repository: repository, saveDelay: .milliseconds(10))
        let list = PageListViewModel(repository: repository)
        list.reload()

        editor.editorDidChangeText("Notes!")       // a save is pending
        list.setColor(.pink, for: page.id)
        editor.refreshFromStore()
        try await Task.sleep(for: .milliseconds(80)) // the pending save lands

        #expect(try repository.page(id: page.id)?.color == .pink)
        #expect(try repository.page(id: page.id)?.body == "Notes!")
    }

    @Test("Pinned pages come first, and unpinning puts them back in place")
    func pinning() throws {
        let pages = [
            Page(body: "A", sortKey: 1024),
            Page(body: "B", sortKey: 2048),
            Page(body: "C", sortKey: 3072),
        ]
        let repository = InMemoryPageRepository(pages: pages)
        let viewModel = PageListViewModel(repository: repository)
        viewModel.reload()

        viewModel.setPinned(true, for: [pages[2].id])
        #expect(viewModel.pages.map(\.body) == ["C", "A", "B"])
        #expect(viewModel.pinnedPages.map(\.body) == ["C"])
        #expect(try repository.page(id: pages[2].id)?.modifiedAt == pages[2].modifiedAt)

        viewModel.setPinned(false, for: [pages[2].id])
        #expect(viewModel.pages.map(\.body) == ["A", "B", "C"])
        #expect(viewModel.pinnedPages.isEmpty)
    }

    @Test("A draft can't be pinned")
    func draftNotPinnable() {
        let viewModel = PageListViewModel(repository: InMemoryPageRepository())
        let id = viewModel.createPage()
        #expect(!viewModel.canPin(id))
        viewModel.setPinned(true, for: [id])
        #expect(viewModel.pinnedPages.isEmpty)
    }

    @Test("Moving inside the unpinned section ignores pinned pages")
    func moveBelowPinned() throws {
        let pages = [
            Page(body: "Pin", sortKey: 1024, isPinned: true),
            Page(body: "A", sortKey: 2048),
            Page(body: "B", sortKey: 3072),
        ]
        let viewModel = PageListViewModel(repository: InMemoryPageRepository(pages: pages))
        viewModel.reload()

        viewModel.move(fromOffsets: [1], toOffset: 0, pinned: false)

        #expect(viewModel.pages.map(\.body) == ["Pin", "B", "A"])
    }

    @Test("A new page goes after every other page, pinned or not")
    func newPageKey() throws {
        let pinned = Page(body: "Pin", sortKey: 5000, isPinned: true)
        let other = Page(body: "A", sortKey: 1024)
        let viewModel = PageListViewModel(repository: InMemoryPageRepository(pages: [pinned, other]))
        viewModel.reload()
        let id = viewModel.createPage()
        #expect(try #require(viewModel.page(id: id)).sortKey > 5000)
        #expect(viewModel.pages.last?.id == id)
    }
}
