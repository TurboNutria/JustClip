import Foundation
import JustClipDomain
import Observation

/// An edit the user can undo as one step.
public enum EditCommand: Equatable, Sendable {
    case format(FormatCommand)
    case toggleCheckbox
    case insertDrawing
    case insertImage
}

/// Where the latest change to ``EditorViewModel/text`` came from, so the editor knows
/// whether it belongs on its undo stack.
public enum TextChange: Equatable, Sendable {
    /// Typed in the editor, which already has it on its undo stack. A follow-up fix
    /// (a pasted drawing line getting its own copy) is applied without a new undo step.
    case typing
    /// A command such as a toolbar button: one undoable step.
    case command(EditCommand)
    /// Came from somewhere else (another device). The editor's undo history no longer
    /// matches the text, so it's cleared.
    case external
}

/// Drives the editor for one page: text, autosave, formatting and drawings.
@Observable
public final class EditorViewModel {
    public private(set) var page: Page
    /// Where the editor's cursor/selection is, in UTF-16 units. The text view keeps it updated.
    public var selection = NSRange(location: 0, length: 0)
    public private(set) var errorMessage: String?
    /// Goes up whenever a drawing in this page changes (here or on another device),
    /// so the editor knows to re-render drawing images.
    public private(set) var drawingRevision = 0
    /// The drawing being edited inline (outlined, with the tool picker up). Nil when
    /// the user is writing text. On iPhone drawings are edited in a sheet instead.
    public var activeDrawingID: UUID?
    /// See ``TextChange``.
    public private(set) var lastTextChange: TextChange = .typing

    private let repository: any PageRepository
    private let saveDelay: Duration
    @ObservationIgnored private var pendingSave: Task<Void, Never>?
    @ObservationIgnored private var drawingStamps: [UUID: Date] = [:]
    /// Drawing lines seen at the last local edit. Starts empty, so the first edit also
    /// fixes pages that already share a drawing between two lines.
    @ObservationIgnored private var lastDrawingReferences: [UUID] = []

    public init(page: Page, repository: any PageRepository, saveDelay: Duration = .milliseconds(400)) {
        self.page = page
        self.repository = repository
        self.saveDelay = saveDelay
    }

    /// The markdown source. Every edit schedules a save.
    public var text: String {
        get { page.body }
        set {
            guard newValue != page.body else { return }
            page.body = newValue
            page.modifiedAt = .now
            copyBorrowedDrawings()
            scheduleSave()
        }
    }

    /// Gives pasted drawing lines their own drawing (see `DrawingCopies`).
    ///
    /// Only local edits get here; text that arrives from another device goes through
    /// `refreshFromStore`, so two devices never both copy the same drawing.
    private func copyBorrowedDrawings() {
        let references = DrawingReference.drawingIDs(in: page.body)
        guard references != lastDrawingReferences else { return }
        defer { lastDrawingReferences = DrawingReference.drawingIDs(in: page.body) }

        let pageID = page.id
        let needsCopies = !DrawingCopies.needingCopy(in: page.body, pageID: pageID) { id in
            (try? repository.drawing(id: id))?.pageID
        }.isEmpty
        guard needsCopies else { return }

        // A copy belongs to this page, so the page has to be stored first.
        if (try? repository.page(id: pageID)) == nil {
            perform { try repository.save(page) }
        }

        do {
            let adoption = try DrawingCopies.copyBorrowedDrawings(in: page.body, pageID: pageID, repository: repository)
            for copy in adoption.copies { drawingStamps[copy.id] = copy.modifiedAt }
            // Same length as before, so `selection` is still right.
            page.body = adoption.body
            drawingRevision += 1
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// The editor reports its own edits (typing, paste, undo) here.
    public func editorDidChangeText(_ newText: String) {
        lastTextChange = .typing
        text = newText
    }

    public var title: String { page.title }
    public var hasUnsavedChanges: Bool { pendingSave != nil }

    // MARK: Formatting

    public func apply(_ command: FormatCommand) {
        lastTextChange = .command(.format(command))
        let result = MarkdownFormatter.apply(command, to: text, selection: selection)
        text = result.text
        selection = result.selection
    }

    public func toggleCheckbox(at location: Int) {
        lastTextChange = .command(.toggleCheckbox)
        text = MarkdownFormatter.toggleCheckbox(in: text, at: location)
    }

    // MARK: Drawings

    /// Adds a picture (a pasted image, or a Continuity Sketch/photo/scan) on its own line
    /// at the cursor, as one undoable step.
    @discardableResult
    public func insertImage(data: Data, pixelWidth: Int, pixelHeight: Int) -> PageImage? {
        lastTextChange = .command(.insertImage)
        let image = PageImage(pageID: page.id, data: data, pixelWidth: pixelWidth, pixelHeight: pixelHeight)
        let ns = text as NSString
        let location = min(selection.location, ns.length)
        let needsLeadingBreak = location > 0 && ns.character(at: location - 1) != 0x0A
        let line = (needsLeadingBreak ? "\n" : "") + ImageReference.markdown(for: image.id) + "\n"
        text = ns.replacingCharacters(in: NSRange(location: location, length: 0), with: line)
        selection = NSRange(location: location + line.utf16.count, length: 0)

        // The page must exist before an image can point at it.
        flush()
        do {
            try repository.save(image)
            drawingStamps[image.id] = image.modifiedAt
            drawingRevision += 1
            return image
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    public func image(id: UUID) -> PageImage? {
        try? repository.image(id: id)
    }

    /// Adds an empty drawing on its own line at the cursor and returns it.
    @discardableResult
    public func insertDrawing() -> Drawing? {
        lastTextChange = .command(.insertDrawing)
        let drawing = Drawing(pageID: page.id)
        let ns = text as NSString
        let location = min(selection.location, ns.length)
        let needsLeadingBreak = location > 0 && ns.character(at: location - 1) != 0x0A
        let line = (needsLeadingBreak ? "\n" : "") + DrawingReference.markdown(for: drawing.id) + "\n"
        text = ns.replacingCharacters(in: NSRange(location: location, length: 0), with: line)
        selection = NSRange(location: location + line.utf16.count, length: 0)

        // The page must exist before a drawing can point at it.
        flush()
        do {
            try repository.save(drawing)
            return drawing
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    /// Adds a drawing on its own line at the end of the page, with strokes already in it.
    /// Used when the Pencil starts drawing in the empty space below the text.
    @discardableResult
    public func appendDrawing(strokeData: Data, height: Double) -> Drawing? {
        lastTextChange = .command(.insertDrawing)
        let drawing = Drawing(pageID: page.id, strokeData: strokeData, height: height)
        var body = text
        if !body.isEmpty, !body.hasSuffix("\n") { body += "\n" }
        body += DrawingReference.markdown(for: drawing.id) + "\n"
        text = body
        selection = NSRange(location: (body as NSString).length, length: 0)

        flush()
        do {
            try repository.save(drawing)
            drawingStamps[drawing.id] = drawing.modifiedAt
            drawingRevision += 1
            return drawing
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    public func drawing(id: UUID) -> Drawing? {
        try? repository.drawing(id: id)
    }

    /// The drawing to edit for a reference in this page. If its record is gone (a sync
    /// conflict, or it was cleaned up while another device still had the line), a fresh
    /// one with the same ID is returned, so new strokes are saved instead of dropped.
    public func editableDrawing(id: UUID) -> Drawing {
        drawing(id: id) ?? Drawing(id: id, pageID: page.id)
    }

    public func save(_ drawing: Drawing) {
        perform { try repository.save(drawing) }
        drawingStamps[drawing.id] = drawing.modifiedAt
        drawingRevision += 1
    }

    // MARK: Saving

    /// Saves now. Call on disappear, on scene backgrounding, and before switching pages.
    public func flush() {
        pendingSave?.cancel()
        pendingSave = nil
        // An untouched draft is never saved (see PageListViewModel).
        let stored = try? repository.page(id: page.id)
        if page.isBlank, stored == nil { return }
        perform { try repository.save(withSidebarState(of: stored)) }
    }

    /// The editor owns the text; the sidebar owns colour and pinning. Saving takes those
    /// from the store, so a save (e.g. when switching pages) never undoes a pin or colour
    /// picked while this page was open.
    private func withSidebarState(of stored: Page?) -> Page {
        guard let stored else { return page }
        page.color = stored.color
        page.isPinned = stored.isPinned
        return page
    }

    /// Picks up edits from another device, unless there are local edits waiting to save.
    public func refreshFromStore() {
        let stored = try? repository.page(id: page.id)
        if pendingSave == nil, let stored, stored.modifiedAt > page.modifiedAt {
            lastTextChange = .external
            page = stored
        } else if let stored {
            // Colour and pinning (from the sidebar) aren't text edits: take them even
            // while typing is waiting to save.
            if stored.color != page.color { page.color = stored.color }
            if stored.isPinned != page.isPinned { page.isPinned = stored.isPinned }
        }
        refreshDrawingStamps()
    }

    private func refreshDrawingStamps() {
        var stamps: [UUID: Date] = [:]
        for id in DrawingReference.drawingIDs(in: page.body) {
            stamps[id] = (try? repository.drawing(id: id))?.modifiedAt
        }
        // Images too: one synced after its line needs a redraw when it arrives.
        for id in ImageReference.imageIDs(in: page.body) {
            stamps[id] = (try? repository.image(id: id))?.modifiedAt
        }
        if stamps != drawingStamps {
            drawingStamps = stamps
            drawingRevision += 1
        }
    }

    private func scheduleSave() {
        pendingSave?.cancel()
        let delay = saveDelay
        pendingSave = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }

    private func perform(_ work: () throws -> Void) {
        do {
            try work()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
