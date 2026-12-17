import Foundation

/// Adds clips from the ``ShareInbox`` to their pages. The app runs this when it opens
/// or comes to the front.
public enum SharedClipImport {
    /// Imports every waiting clip and returns how many were added.
    ///
    /// A clip whose page was deleted meanwhile starts a new page instead of being lost.
    /// Each clip leaves the inbox only after its page is saved, so a failure part-way
    /// through never drops a clip; it's retried next time.
    @MainActor
    @discardableResult
    public static func run(inbox: any ShareInbox, repository: any PageRepository, now: Date = .now) throws -> Int {
        var imported = 0
        for clip in try inbox.pending() {
            let text = CodeBlock.wrappedClip(clip.markdown)
            guard !text.isEmpty else {
                try inbox.remove(id: clip.id)
                continue
            }

            var page: Page
            if case .page(let id) = clip.destination, var existing = try repository.page(id: id) {
                existing.body = ClipInsertion.inserting(text, into: existing.body, at: clip.position)
                existing.modifiedAt = now
                page = existing
            } else {
                let lastKey = try repository.pages().last?.sortKey
                page = Page(body: text, sortKey: PageOrdering.key(after: lastKey), createdAt: now, modifiedAt: now)
            }

            try repository.save(page)
            // Images need their page stored first.
            for shared in clip.images {
                try repository.save(PageImage(
                    id: shared.id,
                    pageID: page.id,
                    data: shared.data,
                    pixelWidth: shared.pixelWidth,
                    pixelHeight: shared.pixelHeight,
                    modifiedAt: now
                ))
            }
            let adoption = try DrawingCopies.copyBorrowedDrawings(in: page.body, pageID: page.id, repository: repository)
            if adoption.body != page.body {
                page.body = adoption.body
                try repository.save(page)
            }
            try inbox.remove(id: clip.id)
            imported += 1
        }
        return imported
    }

    /// The pages the share extension offers, in sidebar order.
    public static func directory(of pages: [Page]) -> [PageSummary] {
        pages.filter { !$0.isBlank }.map { PageSummary(id: $0.id, title: $0.title) }
    }
}
