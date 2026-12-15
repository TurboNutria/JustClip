import Foundation

/// Storage for pages and their drawings.
///
/// ViewModels only see this protocol. The app injects the SwiftData + CloudKit
/// implementation from `JustClipData`; tests and previews use ``InMemoryPageRepository``.
@MainActor
public protocol PageRepository: AnyObject {
    /// All pages, sorted by ``Page/sortKey``.
    func pages() throws -> [Page]
    func page(id: UUID) throws -> Page?
    /// Inserts or updates.
    func save(_ page: Page) throws
    /// Deletes the page and its drawings.
    func deletePage(id: UUID) throws

    func drawing(id: UUID) throws -> Drawing?
    func save(_ drawing: Drawing) throws
    func deleteDrawing(id: UUID) throws
    /// Every drawing whose page is known, without stroke data (cheap to list).
    /// Drawings that arrived through iCloud before their page are left out.
    func drawingSummaries() throws -> [DrawingSummary]

    func image(id: UUID) throws -> PageImage?
    /// Inserts or updates. The image's page must already be saved.
    func save(_ image: PageImage) throws
    func deleteImage(id: UUID) throws
    /// Every image whose page is known, without the picture data (cheap to list).
    func imageSummaries() throws -> [DrawingSummary]

    /// Fires whenever stored data changes, locally or from another device via iCloud.
    func changes() -> AsyncStream<Void>
}
