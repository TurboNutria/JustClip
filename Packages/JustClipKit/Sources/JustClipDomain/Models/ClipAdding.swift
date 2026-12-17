import Foundation

/// Adds a clip of text to a page, or starts a new page with it. Shared by the Mac menu
/// bar popover and the "Add to ScratchClip" action in Shortcuts and Siri.
public enum ClipAdding {
    /// Adds `text` to page `pageID` at `position`. With no page, or one that's been
    /// deleted, the clip starts a new page at the end of the list instead of being lost.
    /// Returns the saved page, or nil when the clip is only whitespace.
    @MainActor
    @discardableResult
    public static func add(
        _ text: String,
        toPage pageID: Page.ID?,
        at position: ClipPosition = .bottom,
        repository: any PageRepository,
        now: Date = .now
    ) throws -> Page? {
        let clip = CodeBlock.wrappedClip(text.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !clip.isEmpty else { return nil }

        var page: Page
        if let pageID, var existing = try repository.page(id: pageID) {
            existing.body = ClipInsertion.inserting(clip, into: existing.body, at: position)
            existing.modifiedAt = now
            page = existing
        } else {
            let lastKey = try repository.pages().last?.sortKey
            page = Page(body: clip, sortKey: PageOrdering.key(after: lastKey), createdAt: now, modifiedAt: now)
        }

        try repository.save(page)
        // A pasted drawing line gets its own copy in this page (same rule as the editor).
        // The page is saved first because a drawing must belong to a stored page.
        let adoption = try DrawingCopies.copyBorrowedDrawings(in: page.body, pageID: page.id, repository: repository)
        if adoption.body != page.body {
            page.body = adoption.body
            try repository.save(page)
        }
        return page
    }
}
