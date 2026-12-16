import Foundation
import SwiftData

// CloudKit-backed SwiftData rules these models follow:
//  - every attribute has a default (or is optional),
//  - no `@Attribute(.unique)`,
//  - relationships are optional.

@Model
final class PageRecord {
    var id: UUID = UUID()
    var body: String = ""
    var sortKey: Double = 0
    /// `PageColor` raw value; nil means automatic. Optional, so existing stores and
    /// CloudKit records migrate without a default.
    var colorName: String?
    /// Kept at the top of the sidebar. Defaults to false, so existing records migrate.
    var isPinned: Bool = false
    var createdAt: Date = Date.now
    var modifiedAt: Date = Date.now

    @Relationship(deleteRule: .cascade, inverse: \DrawingRecord.page)
    var drawings: [DrawingRecord]? = []

    @Relationship(deleteRule: .cascade, inverse: \ImageRecord.page)
    var images: [ImageRecord]? = []

    init(id: UUID, body: String, sortKey: Double, createdAt: Date, modifiedAt: Date) {
        self.id = id
        self.body = body
        self.sortKey = sortKey
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt
    }
}

@Model
final class DrawingRecord {
    var id: UUID = UUID()
    /// PKDrawing data. Stored outside the row and synced as a CloudKit asset.
    @Attribute(.externalStorage) var strokeData: Data = Data()
    var height: Double = 240
    var modifiedAt: Date = Date.now
    var page: PageRecord?

    init(id: UUID, strokeData: Data, height: Double, modifiedAt: Date) {
        self.id = id
        self.strokeData = strokeData
        self.height = height
        self.modifiedAt = modifiedAt
    }
}

@Model
final class ImageRecord {
    var id: UUID = UUID()
    /// PNG or JPEG. Stored outside the row and synced as a CloudKit asset.
    @Attribute(.externalStorage) var data: Data = Data()
    var pixelWidth: Int = 0
    var pixelHeight: Int = 0
    var modifiedAt: Date = Date.now
    var page: PageRecord?

    init(id: UUID, data: Data, pixelWidth: Int, pixelHeight: Int, modifiedAt: Date) {
        self.id = id
        self.data = data
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.modifiedAt = modifiedAt
    }
}
