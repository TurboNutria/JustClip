import CoreGraphics
import Foundation
import ImageIO
import JustClipDomain
import UniformTypeIdentifiers
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Decodes page images for the editor and keeps them cached.
@MainActor
final class PageImageProvider {
    private var cache: [UUID: (stamp: Date, image: PlatformImage)] = [:]
    private let load: (UUID) -> PageImage?

    init(load: @escaping (UUID) -> PageImage?) {
        self.load = load
    }

    /// The stored image record (for its size) and the decoded picture, if it has arrived.
    func image(for id: UUID) -> (record: PageImage, picture: PlatformImage?)? {
        guard let record = load(id) else { return nil }
        if let cached = cache[id], cached.stamp == record.modifiedAt {
            return (record, cached.image)
        }
        guard let picture = PlatformImage(data: record.data) else { return (record, nil) }
        cache[id] = (record.modifiedAt, picture)
        return (record, picture)
    }
}

/// Turns whatever arrives (paste, Continuity Sketch/photo/scan, a share) into image data
/// worth storing and syncing: at most 2048 px on the long side, PNG when it has
/// transparency (sketches), JPEG otherwise (photos, scans).
enum ImageNormalizer {
    struct Result {
        let data: Data
        let pixelWidth: Int
        let pixelHeight: Int
    }

    static let maxPixels = 2048

    static func normalize(_ data: Data) -> Result? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }

        let hasAlpha: Bool = switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: false
        default: true
        }
        let type = hasAlpha ? UTType.png : UTType.jpeg
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, type.identifier as CFString, 1, nil) else { return nil }
        let properties: [CFString: Any] = hasAlpha ? [:] : [kCGImageDestinationLossyCompressionQuality: 0.82]
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return Result(data: output as Data, pixelWidth: image.width, pixelHeight: image.height)
    }
}
