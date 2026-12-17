import Foundation

/// A single ScratchClip page. The body is plain markdown; everything else is derived from it.
public struct Page: Identifiable, Hashable, Sendable {
    public let id: UUID
    public var body: String
    /// Position in the sidebar. See ``PageOrdering``.
    public var sortKey: Double
    /// The colour picked for the page, or nil for automatic (see `PageColor`).
    public var color: PageColor?
    /// Pinned pages stay at the top of the sidebar, above the rest.
    public var isPinned: Bool
    public let createdAt: Date
    public var modifiedAt: Date

    public init(
        id: UUID = UUID(),
        body: String = "",
        sortKey: Double = 0,
        color: PageColor? = nil,
        isPinned: Bool = false,
        createdAt: Date = .now,
        modifiedAt: Date = .now
    ) {
        self.id = id
        self.body = body
        self.sortKey = sortKey
        self.color = color
        self.isPinned = isPinned
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt
    }

    /// The first line of the body, without markdown syntax. Falls back to ``PageTitle/placeholder``.
    public var title: String { PageTitle.title(from: body) }

    /// The first line of content after the title, for the sidebar's second line.
    public var preview: String { PageTitle.preview(from: body) }

    public var isBlank: Bool {
        body.allSatisfy(\.isWhitespace)
    }
}
