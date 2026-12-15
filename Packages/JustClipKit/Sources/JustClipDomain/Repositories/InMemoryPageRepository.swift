import Foundation

/// A ``PageRepository`` that keeps everything in memory. For previews and tests.
@MainActor
public final class InMemoryPageRepository: PageRepository {
    private var storedPages: [UUID: Page]
    private var storedDrawings: [UUID: Drawing] = [:]
    private var storedImages: [UUID: PageImage] = [:]
    private var continuations: [UUID: AsyncStream<Void>.Continuation] = [:]

    public init(pages: [Page] = []) {
        storedPages = Dictionary(uniqueKeysWithValues: pages.map { ($0.id, $0) })
    }

    public func pages() throws -> [Page] {
        storedPages.values.sorted { $0.sortKey < $1.sortKey }
    }

    public func page(id: UUID) throws -> Page? {
        storedPages[id]
    }

    public func save(_ page: Page) throws {
        storedPages[page.id] = page
        notify()
    }

    public func deletePage(id: UUID) throws {
        storedPages[id] = nil
        storedDrawings = storedDrawings.filter { $0.value.pageID != id }
        storedImages = storedImages.filter { $0.value.pageID != id }
        notify()
    }

    public func drawing(id: UUID) throws -> Drawing? {
        storedDrawings[id]
    }

    public func save(_ drawing: Drawing) throws {
        storedDrawings[drawing.id] = drawing
        notify()
    }

    public func deleteDrawing(id: UUID) throws {
        storedDrawings[id] = nil
        notify()
    }

    public func drawingSummaries() throws -> [DrawingSummary] {
        storedDrawings.values
            .filter { storedPages[$0.pageID] != nil }
            .map { DrawingSummary(id: $0.id, pageID: $0.pageID, modifiedAt: $0.modifiedAt) }
    }

    public func image(id: UUID) throws -> PageImage? {
        storedImages[id]
    }

    public func save(_ image: PageImage) throws {
        storedImages[image.id] = image
        notify()
    }

    public func deleteImage(id: UUID) throws {
        storedImages[id] = nil
        notify()
    }

    public func imageSummaries() throws -> [DrawingSummary] {
        storedImages.values
            .filter { storedPages[$0.pageID] != nil }
            .map { DrawingSummary(id: $0.id, pageID: $0.pageID, modifiedAt: $0.modifiedAt) }
    }

    public func changes() -> AsyncStream<Void> {
        let (stream, continuation) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let token = UUID()
        continuations[token] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?.continuations[token] = nil }
        }
        return stream
    }

    private func notify() {
        continuations.values.forEach { $0.yield() }
    }
}

public extension InMemoryPageRepository {
    /// A few pages for SwiftUI previews.
    static func preview() -> InMemoryPageRepository {
        InMemoryPageRepository(pages: [
            Page(body: "Grocery run\n- [x] milk\n- [ ] eggs\n- [ ] coffee beans", sortKey: 1024),
            Page(body: "# Standup notes\nBlocked on CloudKit schema", sortKey: 2048),
            Page(body: "# Launch ideas\n- Share extension → clip straight to a page\n- Widget showing the **last clip**", sortKey: 3072),
        ])
    }
}
