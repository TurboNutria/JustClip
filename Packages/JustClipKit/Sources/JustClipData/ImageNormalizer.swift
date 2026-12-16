import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Turns whatever arrives (paste, Continuity Sketch/photo/scan, a share) into image data
/// worth storing and syncing: at most 2048 px on the long side, PNG when it has
/// transparency (sketches), JPEG otherwise (photos, scans).
///
/// Used by the editor and by the share extension, which runs it before a picture goes
/// into the inbox so the clip file stays small.
public enum ImageNormalizer {
    public struct Result: Sendable {
        public let data: Data
        public let pixelWidth: Int
        public let pixelHeight: Int
    }

    public static let maxPixels = 2048

    /// Decodes with ImageIO's thumbnailer, so even a huge photo is never fully decoded
    /// in memory (share extensions have a tight memory limit).
    public static func normalize(_ data: Data) -> Result? {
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
