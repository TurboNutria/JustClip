import Foundation
import JustClipDomain
import Observation

/// Drives the Mac menu bar popover: type or paste a clip, pick a page, add it.
/// It can also search the pages, to open one in the app.
@Observable
public final class QuickAddViewModel {
    public var text = ""
    public var targetPageID: Page.ID?
    public var position: ClipPosition = .bottom
    public private(set) var pages: [Page] = [] {
        didSet { updateSearchResults() }
    }
    public var searchQuery = "" {
        didSet { updateSearchResults() }
    }
    public private(set) var searchResults: [PageSearch.Result] = []
    /// Short confirmation such as "Added to Grocery run". Cleared when the next clip starts.
    public private(set) var confirmation: String?
    public private(set) var errorMessage: String?

    private let repository: any PageRepository

    public init(repository: any PageRepository, lastTargetPageID: Page.ID? = nil) {
        self.repository = repository
        self.targetPageID = lastTargetPageID
    }

    public var canAdd: Bool {
        !text.allSatisfy(\.isWhitespace)
    }

    public var targetPage: Page? {
        pages.first { $0.id == targetPageID }
    }

    private func updateSearchResults() {
        searchResults = PageSearch.results(for: searchQuery, in: pages)
    }

    /// Call when the popover opens.
    public func reload() {
        do {
            pages = try repository.pages()
            if targetPage == nil { targetPageID = pages.last?.id }
            confirmation = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Adds the clip to the target page (or a new page if there are none).
    /// Returns true when the clip was saved, so the popover knows it can close.
    @discardableResult
    public func add() -> Bool {
        guard canAdd else { return false }
        guard var page = targetPage else {
            return addToNewPage()
        }
        page.body = ClipInsertion.inserting(text, into: page.body, at: position)
        page.modifiedAt = .now
        return commit(page)
    }

    /// Makes a new page whose first line (and title) is the clip.
    @discardableResult
    public func addToNewPage() -> Bool {
        guard canAdd else { return false }
        let page = Page(
            body: text.trimmingCharacters(in: .whitespacesAndNewlines),
            sortKey: PageOrdering.key(after: pages.last?.sortKey)
        )
        return commit(page)
    }

    private func commit(_ page: Page) -> Bool {
        do {
            var page = page
            try repository.save(page)
            // A pasted drawing line gets its own copy in this page (same rule as the
            // editor). The page is saved first because a drawing must belong to a stored page.
            let adoption = try DrawingCopies.copyBorrowedDrawings(in: page.body, pageID: page.id, repository: repository)
            if adoption.body != page.body {
                page.body = adoption.body
                try repository.save(page)
            }
            targetPageID = page.id
            text = ""
            confirmation = "Added to \(page.title)"
            errorMessage = nil
            pages = try repository.pages()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}
