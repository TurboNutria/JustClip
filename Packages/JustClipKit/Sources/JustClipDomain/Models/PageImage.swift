import Foundation

/// A picture in a page: a photo, a document scan, or a Continuity Sketch.
///
/// Unlike drawings, images aren't edited, so lines that share one (after a paste)
/// all show the same picture without trouble.
public struct PageImage: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let pageID: UUID
    /// PNG or JPEG data.
    public var data: Data
    /// Size in pixels, so the editor can lay the image out before decoding it.
    public var pixelWidth: Int
    public var pixelHeight: Int
    public var modifiedAt: Date

    public init(id: UUID = UUID(), pageID: UUID, data: Data, pixelWidth: Int, pixelHeight: Int, modifiedAt: Date = .now) {
        self.id = id
        self.pageID = pageID
        self.data = data
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.modifiedAt = modifiedAt
    }

    /// "image/png" or "image/jpeg", from the data's signature.
    public var mimeType: String {
        data.starts(with: [0x89, 0x50, 0x4E, 0x47]) ? "image/png" : "image/jpeg"
    }

    /// The height to show the image at, in points, for a column `width` points wide.
    /// Never wider than the column, never upscaled past its @2x size, capped in height.
    public func displayHeight(forWidth width: Double, maximum: Double = 420) -> Double {
        guard pixelWidth > 0, pixelHeight > 0 else { return 120 }
        let naturalWidth = Double(pixelWidth) / 2
        let shownWidth = min(naturalWidth, width)
        let height = shownWidth * Double(pixelHeight) / Double(pixelWidth)
        return min(max(height, 40), maximum)
    }
}
