import Foundation
import JustClipDomain
import Observation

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

    private let repository: any PageRepository
    private let saveDelay: Duration
    @ObservationIgnored private var pendingSave: Task<Void, Never>?
    @ObservationIgnored private var drawingStamps: [UUID: Date] = [:]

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
            scheduleSave()
        }
    }

    public var title: String { page.title }
    public var hasUnsavedChanges: Bool { pendingSave != nil }

    // MARK: Formatting

    public func apply(_ command: FormatCommand) {
        let result = MarkdownFormatter.apply(command, to: text, selection: selection)
        text = result.text
        selection = result.selection
    }

    public func toggleCheckbox(at location: Int) {
        text = MarkdownFormatter.toggleCheckbox(in: text, at: location)
    }

    // MARK: Drawings

    /// Adds an empty drawing on its own line at the cursor and returns it.
    @discardableResult
    public func insertDrawing() -> Drawing? {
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
        if page.isBlank, (try? repository.page(id: page.id)) == nil { return }
        perform { try repository.save(page) }
    }

    /// Picks up edits from another device, unless there are local edits waiting to save.
    public func refreshFromStore() {
        if pendingSave == nil,
           let stored = try? repository.page(id: page.id),
           stored.modifiedAt > page.modifiedAt {
            page = stored
        }
        refreshDrawingStamps()
    }

    private func refreshDrawingStamps() {
        var stamps: [UUID: Date] = [:]
        for id in DrawingReference.drawingIDs(in: page.body) {
            stamps[id] = (try? repository.drawing(id: id))?.modifiedAt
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
