import Foundation

/// A drawing without its strokes, for bookkeeping.
public struct DrawingSummary: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let pageID: UUID
    public let modifiedAt: Date

    public init(id: UUID, pageID: UUID, modifiedAt: Date) {
        self.id = id
        self.pageID = pageID
        self.modifiedAt = modifiedAt
    }
}

/// Removes drawings that no page refers to any more.
///
/// Deleting a drawing's line doesn't delete its strokes straight away, because the line
/// can come back: undo, an offline device that still has it, or a cut and paste into
/// another page. A drawing is only removed once
/// - no page's text references it (any page, not just its own), and
/// - neither the drawing nor its page has been edited for ``gracePeriod``.
///
/// Drawings whose page hasn't synced yet never get here (see
/// ``PageRepository/drawingSummaries()``), so a half-finished iCloud import is safe.
public enum DrawingCleanup {
    public static let gracePeriod: TimeInterval = 7 * 24 * 60 * 60

    /// The drawings that can be deleted. Pure, so the rules are easy to test.
    public static func orphanedDrawingIDs(
        pages: [Page],
        drawings: [DrawingSummary],
        now: Date,
        gracePeriod: TimeInterval = gracePeriod
    ) -> [UUID] {
        let referenced = Set(pages.flatMap { DrawingReference.drawingIDs(in: $0.body) })
        let pageEdits = Dictionary(pages.map { ($0.id, $0.modifiedAt) }, uniquingKeysWith: max)

        return drawings.filter { drawing in
            guard !referenced.contains(drawing.id) else { return false }
            let lastTouched = max(drawing.modifiedAt, pageEdits[drawing.pageID] ?? .distantPast)
            return now.timeIntervalSince(lastTouched) > gracePeriod
        }
        .map(\.id)
    }

    /// Deletes orphaned drawings and returns how many were removed.
    @MainActor
    @discardableResult
    public static func run(using repository: any PageRepository, now: Date = .now) throws -> Int {
        let orphans = orphanedDrawingIDs(
            pages: try repository.pages(),
            drawings: try repository.drawingSummaries(),
            now: now
        )
        for id in orphans {
            try repository.deleteDrawing(id: id)
        }
        return orphans.count
    }
}
