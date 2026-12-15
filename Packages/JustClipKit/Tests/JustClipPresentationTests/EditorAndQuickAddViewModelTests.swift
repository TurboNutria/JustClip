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

    @Test("Whitespace-only clips are ignored")
    func blank() throws {
        let repository = InMemoryPageRepository()
        let viewModel = QuickAddViewModel(repository: repository)
        viewModel.text = "   "
        #expect(!viewModel.add())
        #expect(try repository.pages().isEmpty)
    }
}
