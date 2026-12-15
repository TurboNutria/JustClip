import JustClipDomain
import PencilKit
import SwiftUI

/// A small picture of a drawing for the page list. Rendered once per edit and cached.
struct DrawingThumbnail: View {
    let drawing: Drawing?

    var body: some View {
        if let drawing, let image = Self.image(for: drawing) {
            #if os(iOS)
            Image(uiImage: image).resizable().scaledToFit()
            #else
            Image(nsImage: image).resizable().scaledToFit()
            #endif
        } else {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                .foregroundStyle(.tertiary)
                .frame(width: 60)
        }
    }

    nonisolated(unsafe) private static let cache = NSCache<NSString, PlatformImage>()

    private static func image(for drawing: Drawing) -> PlatformImage? {
        let key = "\(drawing.id.uuidString)-\(drawing.modifiedAt.timeIntervalSinceReferenceDate)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let strokes = try? PKDrawing(data: drawing.strokeData), !strokes.strokes.isEmpty else { return nil }
        let image = strokes.image(from: strokes.bounds.insetBy(dx: -4, dy: -4), scale: 1)
        cache.setObject(image, forKey: key)
        return image
    }
}
