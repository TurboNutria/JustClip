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
        orphans(referenced: Set(pages.flatMap { DrawingReference.drawingIDs(in: $0.body) }), pages: pages, attachments: drawings, now: now, gracePeriod: gracePeriod)
    }

    /// The same rules for images: unreferenced, and untouched for the grace period.
    public static func orphanedImageIDs(
        pages: [Page],
        images: [DrawingSummary],
        now: Date,
        gracePeriod: TimeInterval = gracePeriod
    ) -> [UUID] {
        orphans(referenced: Set(pages.flatMap { ImageReference.imageIDs(in: $0.body) }), pages: pages, attachments: images, now: now, gracePeriod: gracePeriod)
    }

    private static func orphans(
        referenced: Set<UUID>,
        pages: [Page],
        attachments drawings: [DrawingSummary],
        now: Date,
        gracePeriod: TimeInterval
    ) -> [UUID] {
        let pageEdits = Dictionary(pages.map { ($0.id, $0.modifiedAt) }, uniquingKeysWith: max)

        return drawings.filter { drawing in
            guard !referenced.contains(drawing.id) else { return false }
            let lastTouched = max(drawing.modifiedAt, pageEdits[drawing.pageID] ?? .distantPast)
            return now.timeIntervalSince(lastTouched) > gracePeriod
        }
        .map(\.id)
    }

    /// Deletes orphaned drawings and images, and returns how many were removed.
    @MainActor
    @discardableResult
    public static func run(using repository: any PageRepository, now: Date = .now) throws -> Int {
        let pages = try repository.pages()
        let drawings = orphanedDrawingIDs(pages: pages, drawings: try repository.drawingSummaries(), now: now)
        for id in drawings {
            try repository.deleteDrawing(id: id)
        }
        let images = orphanedImageIDs(pages: pages, images: try repository.imageSummaries(), now: now)
        for id in images {
            try repository.deleteImage(id: id)
        }
        return drawings.count + images.count
    }
}
