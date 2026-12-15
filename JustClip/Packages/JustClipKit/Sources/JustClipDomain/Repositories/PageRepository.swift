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

    /// Fires whenever stored data changes, locally or from another device via iCloud.
    func changes() -> AsyncStream<Void>
}
