import JustClipDomain
import SwiftUI

/// A small picture of a page image for the list. Decoded once per image and cached.
struct ImageThumbnail: View {
    let image: PageImage?

    var body: some View {
        if let image, let picture = Self.picture(for: image) {
            #if os(iOS)
            Image(uiImage: picture).resizable().scaledToFit()
                .clipShape(.rect(cornerRadius: 6))
            #else
            Image(nsImage: picture).resizable().scaledToFit()
                .clipShape(.rect(cornerRadius: 6))
            #endif
        } else {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(.quaternary)
                .frame(width: 48)
        }
    }

    nonisolated(unsafe) private static let cache = NSCache<NSString, PlatformImage>()

    private static func picture(for image: PageImage) -> PlatformImage? {
        let key = "\(image.id.uuidString)-\(image.modifiedAt.timeIntervalSinceReferenceDate)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let picture = PlatformImage(data: image.data) else { return nil }
        cache.setObject(picture, forKey: key)
        return picture
    }
}
