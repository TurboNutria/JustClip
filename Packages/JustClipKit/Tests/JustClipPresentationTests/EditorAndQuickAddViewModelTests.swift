import Foundation
import JustClipDomain
import Testing
@testable import JustClipPresentation

@MainActor
@Suite("EditorViewModel")
struct EditorViewModelTests {
    @Test("Editing saves after the delay")
    func autosave() async throws {
        let repository = InMemoryPageRepository()
        let viewModel = EditorViewModel(page: Page(), repository: repository, saveDelay: .milliseconds(10))
        viewModel.text = "Hello"
        #expect(viewModel.hasUnsavedChanges)

        try await Task.sleep(for: .milliseconds(100))
        #expect(try repository.pages().map(\.body) == ["Hello"])
        #expect(!viewModel.hasUnsavedChanges)
    }

    @Test("An untouched draft is never saved")
    func blankDraftNotSaved() throws {
        let repository = InMemoryPageRepository()
        EditorViewModel(page: Page(), repository: repository).flush()
        #expect(try repository.pages().isEmpty)
    }

    @Test("Switching away from a page pinned while open keeps it pinned")
    func flushKeepsPin() throws {
        let page = Page(body: "Notes", sortKey: 1024)
        let repository = InMemoryPageRepository(pages: [page])
        let editor = EditorViewModel(page: page, repository: repository)
        let list = PageListViewModel(repository: repository)
        list.reload()

        list.setPinned(true, for: [page.id])
        editor.flush() // what switching to another page does

        #expect(try repository.page(id: page.id)?.isPinned == true)
    }

    @Test("Typing after a pin, before the store refresh, keeps both")
    func typingKeepsPinAndColour() throws {
        let page = Page(body: "Notes", sortKey: 1024, color: .blue)
        let repository = InMemoryPageRepository(pages: [page])
        let editor = EditorViewModel(page: page, repository: repository)
        let list = PageListViewModel(repository: repository)
        list.reload()

        list.setPinned(true, for: [page.id])
        list.setColor(.green, for: page.id)
        editor.text = "Notes, edited"
        editor.flush()

        let stored = try #require(try repository.page(id: page.id))
        #expect(stored.isPinned)
        #expect(stored.color == .green)
        #expect(stored.body == "Notes, edited")
    }

    @Test("A store refresh picks up a pin from the sidebar")
    func refreshTakesPin() {
        let page = Page(body: "Notes", sortKey: 1024)
        let repository = InMemoryPageRepository(pages: [page])
        let editor = EditorViewModel(page: page, repository: repository)
        let list = PageListViewModel(repository: repository)
        list.reload()

        list.setPinned(true, for: [page.id])
        editor.refreshFromStore()

        #expect(editor.page.isPinned)
    }

    @Test("Formatting uses the current selection")
    func formatting() {
        let viewModel = EditorViewModel(page: Page(body: "Title"), repository: InMemoryPageRepository())
        viewModel.selection = NSRange(location: 0, length: 0)
        viewModel.apply(.heading)
        #expect(viewModel.text == "# Title")
    }

    @Test("Inserting a drawing saves the page first, then the drawing on its own line")
    func insertDrawing() throws {
        let repository = InMemoryPageRepository()
        let viewModel = EditorViewModel(page: Page(body: "Sketch"), repository: repository)
        viewModel.selection = NSRange(location: 6, length: 0)

        let drawing = try #require(viewModel.insertDrawing())
        #expect(viewModel.activeDrawingID == drawing.id)

        #expect(viewModel.text == "Sketch\n" + DrawingReference.markdown(for: drawing.id) + "\n")
        #expect(try repository.page(id: viewModel.page.id) != nil)
        #expect(try repository.drawing(id: drawing.id) != nil)
    }

    @Test("Drawing in the empty space below the text appends a drawing line with the strokes")
    func appendDrawing() throws {
        let repository = InMemoryPageRepository()
        let viewModel = EditorViewModel(page: Page(body: "Notes"), repository: repository)
        let revision = viewModel.drawingRevision

        let drawing = try #require(viewModel.appendDrawing(strokeData: Data([7]), height: 300))

        #expect(viewModel.text == "Notes\n" + DrawingReference.markdown(for: drawing.id) + "\n")
        #expect(try repository.drawing(id: drawing.id)?.strokeData == Data([7]))
        #expect(try repository.drawing(id: drawing.id)?.height == 300)
        #expect(viewModel.drawingRevision == revision + 1)
    }

    @Test("Appending to a page that ends with a newline doesn't add a blank line")
    func appendAfterNewline() throws {
        let viewModel = EditorViewModel(page: Page(body: "Notes\n"), repository: InMemoryPageRepository())
        let drawing = try #require(viewModel.appendDrawing(strokeData: Data(), height: 240))
        #expect(viewModel.text == "Notes\n" + DrawingReference.markdown(for: drawing.id) + "\n")
    }

    @Test("A reference whose drawing is missing can still be drawn into and saved")
    func missingDrawingIsRecreated() throws {
        let repository = InMemoryPageRepository()
        let missing = UUID()
        let viewModel = EditorViewModel(page: Page(body: "Lost\n" + DrawingReference.markdown(for: missing)), repository: repository)
        viewModel.flush()

        var drawing = viewModel.editableDrawing(id: missing)
        #expect(drawing.id == missing)
        #expect(drawing.pageID == viewModel.page.id)

        drawing.strokeData = Data([1, 2])
        viewModel.save(drawing)
        #expect(try repository.drawing(id: missing)?.strokeData == Data([1, 2]))
    }

    @Test("Pasting a drawing line a second time gives the paste its own copy")
    func pasteDuplicateInSamePage() throws {
        let repository = InMemoryPageRepository()
        let viewModel = EditorViewModel(page: Page(body: "Sketch"), repository: repository)
        viewModel.selection = NSRange(location: 6, length: 0)
        var original = try #require(viewModel.insertDrawing())
        original.strokeData = Data([4, 2])
        original.height = 320
        viewModel.save(original)
        let line = DrawingReference.markdown(for: original.id)

        // The user pastes the same line again at the end.
        viewModel.text += line + "\n"

        let ids = DrawingReference.drawingIDs(in: viewModel.text)
        #expect(ids.count == 2)
        #expect(ids.first == original.id)
        let copyID = try #require(ids.last)
        #expect(copyID != original.id)
        let copy = try #require(try repository.drawing(id: copyID))
        #expect(copy.strokeData == Data([4, 2]))
        #expect(copy.height == 320)
        #expect(copy.pageID == viewModel.page.id)
    }

    @Test("Pasting a drawing from another page copies it into this page")
    func pasteFromAnotherPage() throws {
        let repository = InMemoryPageRepository()
        let other = Page(body: "Other")
        try repository.save(other)
        let borrowed = Drawing(pageID: other.id, strokeData: Data([1]))
        try repository.save(borrowed)

        let viewModel = EditorViewModel(page: Page(body: "Mine"), repository: repository)
        viewModel.text = "Mine\n" + DrawingReference.markdown(for: borrowed.id) + "\n"

        let id = try #require(DrawingReference.drawingIDs(in: viewModel.text).first)
        #expect(id != borrowed.id)
        #expect(try repository.drawing(id: id)?.pageID == viewModel.page.id)
        #expect(try repository.page(id: viewModel.page.id) != nil)
        // The original stays with its page.
        #expect(try repository.drawing(id: borrowed.id)?.pageID == other.id)
    }

    @Test("Moving a drawing line within its own page keeps the same drawing")
    func moveWithinPage() throws {
        let repository = InMemoryPageRepository()
        let viewModel = EditorViewModel(page: Page(body: "Top"), repository: repository)
        viewModel.selection = NSRange(location: 3, length: 0)
        let drawing = try #require(viewModel.insertDrawing())
        let line = DrawingReference.markdown(for: drawing.id)

        viewModel.text = "Top\n"                     // cut
        viewModel.text = line + "\nTop\n"            // paste above

        #expect(DrawingReference.drawingIDs(in: viewModel.text) == [drawing.id])
    }

    @Test("Commands, typing and synced edits are told apart, for undo")
    func textChangeKinds() throws {
        let repository = InMemoryPageRepository()
        let viewModel = EditorViewModel(page: Page(body: "Title"), repository: repository)

        viewModel.editorDidChangeText("Title!")
        #expect(viewModel.lastTextChange == .typing)

        viewModel.selection = NSRange(location: 0, length: 0)
        viewModel.apply(.heading)
        #expect(viewModel.lastTextChange == .command(.format(.heading)))

        viewModel.editorDidChangeText(viewModel.text + "\n- [ ] eggs")
        viewModel.toggleCheckbox(at: (viewModel.text as NSString).length - 1)
        #expect(viewModel.lastTextChange == .command(.toggleCheckbox))

        viewModel.insertDrawing()
        #expect(viewModel.lastTextChange == .command(.insertDrawing))

        // Another device edits the page later.
        viewModel.flush()
        var remote = try #require(try repository.page(id: viewModel.page.id))
        remote.body = "Changed elsewhere"
        remote.modifiedAt = .now.addingTimeInterval(60)
        try repository.save(remote)
        viewModel.refreshFromStore()
        #expect(viewModel.lastTextChange == .external)
        #expect(viewModel.text == "Changed elsewhere")
    }

    @Test("Inserting an image adds its line at the cursor, saves it, and is one undo step")
    func insertImage() throws {
        let repository = InMemoryPageRepository()
        let viewModel = EditorViewModel(page: Page(body: "Sketch"), repository: repository)
        viewModel.selection = NSRange(location: 6, length: 0)

        let image = try #require(viewModel.insertImage(data: Data([1, 2]), pixelWidth: 40, pixelHeight: 20))

        #expect(viewModel.text == "Sketch\n" + ImageReference.markdown(for: image.id) + "\n")
        #expect(viewModel.lastTextChange == .command(.insertImage))
        #expect(try repository.image(id: image.id)?.pageID == viewModel.page.id)
        #expect(viewModel.image(id: image.id)?.pixelWidth == 40)
    }

    @Test("Drawing edits, local or synced, bump the drawing revision")
    func drawingRevision() throws {
        let repository = InMemoryPageRepository()
        let viewModel = EditorViewModel(page: Page(body: "Sketch"), repository: repository)
        var drawing = try #require(viewModel.insertDrawing())
        viewModel.refreshFromStore()
        let afterLoad = viewModel.drawingRevision

        drawing.strokeData = Data([1])
        viewModel.save(drawing)
        #expect(viewModel.drawingRevision == afterLoad + 1)

        // Another device edits the drawing.
        drawing.modifiedAt = .now.addingTimeInterval(60)
        try repository.save(drawing)
        viewModel.refreshFromStore()
        #expect(viewModel.drawingRevision == afterLoad + 2)

        // Nothing changed: no bump.
        viewModel.refreshFromStore()
        #expect(viewModel.drawingRevision == afterLoad + 2)
    }
}

@MainActor
@Suite("QuickAddViewModel")
struct QuickAddViewModelTests {
    @Test("Adds to the last page by default and confirms")
    func addToDefault() throws {
        let page = Page(body: "Groceries\nmilk", sortKey: 1)
        let repository = InMemoryPageRepository(pages: [page])
        let viewModel = QuickAddViewModel(repository: repository)
        viewModel.reload()
        viewModel.text = "eggs"
        #expect(viewModel.add())

        #expect(try repository.page(id: page.id)?.body == "Groceries\nmilk\neggs")
        #expect(viewModel.confirmation == "Added to Groceries")
        #expect(viewModel.text.isEmpty)
    }

    @Test("A clip can start a new page, and becomes its title")
    func newPage() throws {
        let repository = InMemoryPageRepository(pages: [Page(body: "Existing", sortKey: 1024)])
        let viewModel = QuickAddViewModel(repository: repository)
        viewModel.reload()
        viewModel.text = "  Call the dentist \n"
        viewModel.addToNewPage()

        let pages = try repository.pages()
        #expect(pages.map(\.title) == ["Existing", "Call the dentist"])
        #expect(viewModel.targetPageID == pages.last?.id)
    }

    @Test("A drawing line pasted into quick add gets its own copy in the target page")
    func clipWithDrawingFromAnotherPage() throws {
        let source = Page(body: "Sketches", sortKey: 1)
        let target = Page(body: "Inbox", sortKey: 2)
        let repository = InMemoryPageRepository(pages: [source, target])
        let drawing = Drawing(pageID: source.id, strokeData: Data([5]))
        try repository.save(drawing)

        let viewModel = QuickAddViewModel(repository: repository, lastTargetPageID: target.id)
        viewModel.reload()
        viewModel.text = DrawingReference.markdown(for: drawing.id)
        #expect(viewModel.add())

        let body = try #require(try repository.page(id: target.id)?.body)
        let id = try #require(DrawingReference.drawingIDs(in: body).first)
        #expect(id != drawing.id)
        #expect(try repository.drawing(id: id)?.pageID == target.id)
        #expect(try repository.drawing(id: id)?.strokeData == Data([5]))
    }

    @Test("A new page made from a clip with a drawing owns its copy")
    func newPageFromClipWithDrawing() throws {
        let source = Page(body: "Sketches", sortKey: 1)
        let repository = InMemoryPageRepository(pages: [source])
        let drawing = Drawing(pageID: source.id)
        try repository.save(drawing)

        let viewModel = QuickAddViewModel(repository: repository)
        viewModel.reload()
        viewModel.text = "Idea\n" + DrawingReference.markdown(for: drawing.id)
        #expect(viewModel.addToNewPage())

        let newPage = try #require(try repository.pages().last)
        let id = try #require(DrawingReference.drawingIDs(in: newPage.body).first)
        #expect(id != drawing.id)
        #expect(try repository.drawing(id: id)?.pageID == newPage.id)
    }

    @Test("Whitespace-only clips are ignored")
    func blank() throws {
        let repository = InMemoryPageRepository()
        let viewModel = QuickAddViewModel(repository: repository)
        viewModel.text = "   "
        #expect(!viewModel.add())
        #expect(try repository.pages().isEmpty)
    }
}


@MainActor
@Suite("Search")
struct SearchViewModelTests {
    @Test("The sidebar filters as the query changes and follows store changes")
    func sidebar() throws {
        let repository = InMemoryPageRepository(pages: [Page(body: "Groceries\nmilk", sortKey: 1), Page(body: "Ideas", sortKey: 2)])
        let viewModel = PageListViewModel(repository: repository)
        viewModel.launch()
        #expect(!viewModel.isSearching)

        viewModel.searchQuery = "milk"
        #expect(viewModel.isSearching)
        #expect(viewModel.searchResults.map(\.page.title) == ["Groceries"])

        try repository.save(Page(body: "Milk frother", sortKey: 3))
        viewModel.reload()
        #expect(viewModel.searchResults.map(\.page.title) == ["Milk frother", "Groceries"])
    }

    @Test("+ ends the search so the new page shows")
    func newPageEndsSearch() {
        let viewModel = PageListViewModel(repository: InMemoryPageRepository(pages: [Page(body: "Groceries")]))
        viewModel.launch()
        viewModel.searchQuery = "gro"
        let id = viewModel.createPage()
        #expect(viewModel.searchQuery.isEmpty)
        #expect(viewModel.selection == id)
    }

    @Test("Quick add searches the pages it loaded")
    func quickAdd() {
        let viewModel = QuickAddViewModel(repository: InMemoryPageRepository(pages: [Page(body: "Groceries"), Page(body: "Ideas")]))
        viewModel.searchQuery = "idea"
        #expect(viewModel.searchResults.isEmpty) // not loaded yet
        viewModel.reload()
        #expect(viewModel.searchResults.map(\.page.title) == ["Ideas"])
    }
}

@MainActor
@Suite("ShareViewModel")
struct ShareViewModelTests {
    let pages = [PageSummary(id: UUID(), title: "Reading"), PageSummary(id: UUID(), title: "Groceries")]

    @Test("Defaults to the page used last time, else the last page, else a new page")
    func defaultChoice() {
        let inbox = InMemoryShareInbox(pages: pages)
        #expect(ShareViewModel(text: "x", inbox: inbox, lastPageID: pages[0].id).choice == .page(pages[0].id))
        #expect(ShareViewModel(text: "x", inbox: inbox, lastPageID: UUID()).choice == .page(pages[1].id))
        #expect(ShareViewModel(text: "x", inbox: InMemoryShareInbox(), lastPageID: nil).choice == .newPage)
    }

    @Test("Adding drops the clip in the inbox with the chosen page and position")
    func add() throws {
        let inbox = InMemoryShareInbox(pages: pages)
        let viewModel = ShareViewModel(text: "[A post](https://x.y)", inbox: inbox, lastPageID: nil)
        viewModel.choice = .page(pages[0].id)
        viewModel.position = .top
        #expect(viewModel.add())

        let clip = try #require(try inbox.pending().first)
        #expect(clip.text == "[A post](https://x.y)")
        #expect(clip.destination == .page(pages[0].id))
        #expect(clip.position == .top)
    }

    @Test("Empty clips can't be added")
    func empty() throws {
        let inbox = InMemoryShareInbox()
        let viewModel = ShareViewModel(text: "  ", inbox: inbox, lastPageID: nil)
        #expect(!viewModel.add())
        #expect(try inbox.pending().isEmpty)
    }

    @Test("A clip of only pictures can be added once they've loaded; removed ones stay out")
    func images() throws {
        let inbox = InMemoryShareInbox()
        let viewModel = ShareViewModel(text: "", inbox: inbox, lastPageID: nil)
        viewModel.isLoadingImages = true
        #expect(!viewModel.canAdd)

        let kept = SharedImage(data: Data([1]), pixelWidth: 1, pixelHeight: 1)
        let dropped = SharedImage(data: Data([2]), pixelWidth: 1, pixelHeight: 1)
        viewModel.images = [kept, dropped]
        viewModel.isLoadingImages = false
        viewModel.removeImage(id: dropped.id)
        #expect(viewModel.add())
        #expect(try inbox.pending().first?.images == [kept])

        viewModel.removeImage(id: kept.id)
        #expect(!viewModel.canAdd)
    }
}
