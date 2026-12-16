import Foundation
import JustClipDomain
import Observation

/// Drives the sidebar: the list of pages, search, selection, the + button, pinning,
/// reordering and deleting.
///
/// A page made with + (or on first launch) is a *draft*: it shows in the list and
/// can be selected, but isn't saved until something is typed in it. That way a fresh
/// install on each device doesn't sync an empty "New Page" to all the others.
@Observable
public final class PageListViewModel {
    /// Saved pages, pinned ones first, plus the draft (if any) at the end.
    public private(set) var pages: [Page] = []
    public var selection: Page.ID?
    /// The sidebar's search field. While it has words, the list shows ``searchResults``.
    public var searchQuery = "" {
        didSet { updateSearchResults() }
    }
    public private(set) var searchResults: [PageSearch.Result] = []
    public private(set) var errorMessage: String?

    private var draft: Page?
    private let repository: any PageRepository

    public init(repository: any PageRepository) {
        self.repository = repository
    }

    /// Call once when the window appears. Opens on the most recently edited page,
    /// or on a new page when there are none (first launch).
    public func launch() {
        reload()
        if pages.isEmpty {
            createPage()
        } else if selection == nil {
            selection = pages.max(by: { $0.modifiedAt < $1.modifiedAt })?.id
        }
    }

    /// Reloads whenever the store changes, including iCloud imports. Run it from `.task`.
    public func observeChanges() async {
        for await _ in repository.changes() {
            reload()
        }
    }

    public func reload() {
        do {
            var stored = try repository.pages()
            // Pages from before colours (or made by quick add, sharing or another device)
            // get one now, so neighbours differ and the colour stays put.
            let coloured = PageColor.filled(stored)
            if !coloured.isEmpty {
                for page in coloured { try repository.save(page) }
                stored = try repository.pages()
            }
            if let draft, stored.contains(where: { $0.id == draft.id }) {
                self.draft = nil
            }
            pages = PageOrdering.pinnedFirst(stored) + (draft.map { [$0] } ?? [])
            updateSearchResults()
            if let selection, !pages.contains(where: { $0.id == selection }) {
                self.selection = nil
            }
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// The sidebar's "Pinned" section.
    public var pinnedPages: [Page] { pages.filter(\.isPinned) }

    /// Everything else, including the draft.
    public var unpinnedPages: [Page] { pages.filter { !$0.isPinned } }

    public var isSearching: Bool {
        !PageSearch.terms(in: searchQuery).isEmpty
    }

    private func updateSearchResults() {
        searchResults = PageSearch.results(for: searchQuery, in: pages)
    }

    /// The + button. Selects the new page; the editor should take focus.
    /// Ends a search, so the new page is in view.
    @discardableResult
    public func createPage() -> Page.ID {
        if !searchQuery.isEmpty { searchQuery = "" }
        if let draft {
            selection = draft.id
            return draft.id
        }
        let page = Page(sortKey: PageOrdering.key(after: pages.map(\.sortKey).max()), color: nextColor)
        draft = page
        pages.append(page)
        selection = page.id
        return page.id
    }

    /// The colour the + button shows: the one the next new page will get.
    public var nextColor: PageColor {
        if let draft { return draft.displayColor }
        return (unpinnedPages.last ?? pages.last)?.displayColor.next() ?? .orange
    }

    /// Picks a page's colour.
    public func setColor(_ color: PageColor, for id: Page.ID) {
        if var draft, draft.id == id {
            draft.color = color
            self.draft = draft
            pages = pages.map { $0.id == id ? draft : $0 }
            return
        }
        guard var page = pages.first(where: { $0.id == id }) else { return }
        page.color = color
        // A colour change isn't an edit, so it doesn't bump modifiedAt.
        perform { try repository.save(page) }
        reload()
    }

    /// Pins or unpins pages. A draft can't be pinned until something is typed in it.
    /// Like a colour change, this isn't an edit, so it doesn't bump modifiedAt.
    public func setPinned(_ isPinned: Bool, for ids: some Sequence<Page.ID>) {
        for id in ids where !isDraft(id) {
            guard var page = pages.first(where: { $0.id == id }), page.isPinned != isPinned else { continue }
            page.isPinned = isPinned
            perform { try repository.save(page) }
        }
        reload()
    }

    /// Whether a page can be pinned (saved pages only).
    public func canPin(_ id: Page.ID) -> Bool {
        !isDraft(id) && page(id: id) != nil
    }

    /// For image thumbnails in the list.
    public func image(id: UUID) -> PageImage? {
        try? repository.image(id: id)
    }

    /// For drawing thumbnails in the list.
    public func drawing(id: UUID) -> Drawing? {
        try? repository.drawing(id: id)
    }

    public func page(id: Page.ID) -> Page? {
        pages.first { $0.id == id }
    }

    public func isDraft(_ id: Page.ID) -> Bool {
        draft?.id == id
    }

    public func delete(ids: some Sequence<Page.ID>) {
        for id in ids {
            if draft?.id == id {
                draft = nil
            } else {
                perform { try repository.deletePage(id: id) }
            }
        }
        reload()
    }

    /// List reordering within one section (offsets are relative to ``pinnedPages`` or
    /// ``unpinnedPages``). Only the moved page gets a new sort key (fewer sync conflicts).
    public func move(fromOffsets source: IndexSet, toOffset destination: Int, pinned: Bool = false) {
        var reordered = (pinned ? pinnedPages : unpinnedPages).filter { !isDraft($0.id) }
        guard source.allSatisfy({ $0 < reordered.count }) else { return }
        let moved = source.map { reordered[$0] }
        // Same semantics as SwiftUI's `move(fromOffsets:toOffset:)`, without importing SwiftUI here.
        let insertAt = destination - source.filter { $0 < destination }.count
        reordered = reordered.enumerated().filter { !source.contains($0.offset) }.map(\.element)
        reordered.insert(contentsOf: moved, at: min(max(insertAt, 0), reordered.count))

        for page in moved {
            guard let index = reordered.firstIndex(where: { $0.id == page.id }) else { continue }
            let lower = index > 0 ? reordered[index - 1].sortKey : nil
            let upper = index < reordered.count - 1 ? reordered[index + 1].sortKey : nil
            reordered[index].sortKey = PageOrdering.key(between: lower, and: upper)
            perform { try repository.save(reordered[index]) }
        }

        if PageOrdering.needsRebalance(reordered.map(\.sortKey)) {
            for (page, key) in zip(reordered, PageOrdering.rebalanced(count: reordered.count)) {
                var page = page
                page.sortKey = key
                perform { try repository.save(page) }
            }
        }
        reload()
    }

    private func perform(_ work: () throws -> Void) {
        do {
            try work()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
