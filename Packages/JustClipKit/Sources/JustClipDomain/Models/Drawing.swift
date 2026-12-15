import Foundation

/// An inline Apple Pencil drawing that lives inside a page.
///
/// The page body references it with a ``DrawingReference`` line; the strokes live here.
/// `strokeData` is a `PKDrawing.dataRepresentation()` and is opaque to the domain layer,
/// so this module never needs to import PencilKit.
public struct Drawing: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let pageID: UUID
    public var strokeData: Data
    /// Canvas height in points. Width always follows the text column.
    public var height: Double
    public var modifiedAt: Date

    public static let defaultHeight: Double = 240

    public init(
        id: UUID = UUID(),
        pageID: UUID,
        strokeData: Data = Data(),
        height: Double = Drawing.defaultHeight,
        modifiedAt: Date = .now
    ) {
        self.id = id
        self.pageID = pageID
        self.strokeData = strokeData
        self.height = height
        self.modifiedAt = modifiedAt
    }
}
