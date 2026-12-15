import CoreData
import Foundation
import JustClipDomain
import SwiftData

/// SwiftData + CloudKit implementation of ``PageRepository``.
@MainActor
public final class SwiftDataPageRepository: PageRepository {
    private let context: ModelContext

    public init(container: ModelContainer) {
        context = container.mainContext
    }

    // MARK: Pages

    public func pages() throws -> [Page] {
        let descriptor = FetchDescriptor<PageRecord>(sortBy: [SortDescriptor(\.sortKey), SortDescriptor(\.createdAt)])
        return try context.fetch(descriptor).map(\.domain)
    }

    public func page(id: UUID) throws -> Page? {
        try pageRecord(id: id)?.domain
    }

    public func save(_ page: Page) throws {
        if let record = try pageRecord(id: page.id) {
            record.update(from: page)
        } else {
            context.insert(PageRecord(page))
        }
        try context.save()
    }

    public func deletePage(id: UUID) throws {
        guard let record = try pageRecord(id: id) else { return }
        context.delete(record)
        try context.save()
    }

    // MARK: Drawings

    public func drawing(id: UUID) throws -> Drawing? {
        try drawingRecord(id: id)?.domain
    }

    public func save(_ drawing: Drawing) throws {
        if let record = try drawingRecord(id: drawing.id) {
            record.update(from: drawing)
        } else {
            guard let page = try pageRecord(id: drawing.pageID) else {
                throw RepositoryError.pageNotFound(drawing.pageID)
            }
            let record = DrawingRecord(drawing)
            context.insert(record)
            record.page = page
        }
        try context.save()
    }

    public func deleteDrawing(id: UUID) throws {
        guard let record = try drawingRecord(id: id) else { return }
        context.delete(record)
        try context.save()
    }

    public func drawingSummaries() throws -> [DrawingSummary] {
        // Reading id, date and page doesn't load the stroke data, which lives outside the row.
        try context.fetch(FetchDescriptor<DrawingRecord>()).compactMap { record in
            guard let pageID = record.page?.id else { return nil }
            return DrawingSummary(id: record.id, pageID: pageID, modifiedAt: record.modifiedAt)
        }
    }

    // MARK: Images

    public func image(id: UUID) throws -> PageImage? {
        try imageRecord(id: id)?.domain
    }

    public func save(_ image: PageImage) throws {
        if let record = try imageRecord(id: image.id) {
            record.update(from: image)
        } else {
            guard let page = try pageRecord(id: image.pageID) else {
                throw RepositoryError.pageNotFound(image.pageID)
            }
            let record = ImageRecord(image)
            context.insert(record)
            record.page = page
        }
        try context.save()
    }

    public func deleteImage(id: UUID) throws {
        guard let record = try imageRecord(id: id) else { return }
        context.delete(record)
        try context.save()
    }

    public func imageSummaries() throws -> [DrawingSummary] {
        try context.fetch(FetchDescriptor<ImageRecord>()).compactMap { record in
            guard let pageID = record.page?.id else { return nil }
            return DrawingSummary(id: record.id, pageID: pageID, modifiedAt: record.modifiedAt)
        }
    }

    private func imageRecord(id: UUID) throws -> ImageRecord? {
        var descriptor = FetchDescriptor<ImageRecord>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    // MARK: Changes

    public func changes() -> AsyncStream<Void> {
        let (stream, continuation) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let center = NotificationCenter.default
        // Local saves from any context, plus imports from CloudKit.
        let names: [Notification.Name] = [ModelContext.didSave, .NSPersistentStoreRemoteChange]
        let tokens = names.map { name in
            center.addObserver(forName: name, object: nil, queue: nil) { _ in continuation.yield() }
        }
        nonisolated(unsafe) let observers = tokens
        continuation.onTermination = { _ in observers.forEach(center.removeObserver) }
        return stream
    }

    // MARK: Private

    private func pageRecord(id: UUID) throws -> PageRecord? {
        var descriptor = FetchDescriptor<PageRecord>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    private func drawingRecord(id: UUID) throws -> DrawingRecord? {
        var descriptor = FetchDescriptor<DrawingRecord>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }
}

public enum RepositoryError: Error, Equatable {
    case pageNotFound(UUID)
}
