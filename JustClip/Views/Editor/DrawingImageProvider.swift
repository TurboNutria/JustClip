import JustClipDomain
import PencilKit

/// Measures drawings for the editor and, where needed, renders them to images.
///
/// macOS shows drawings as images. iOS overlays a live PencilKit canvas instead,
/// so there it only needs heights and whether a drawing is empty.
@MainActor
final class DrawingImageProvider {
    struct Rendered {
        /// Nil for an empty drawing, or when images aren't rendered (iOS).
        let image: PlatformImage?
        let height: CGFloat
        let isEmpty: Bool
    }

    private var cache: [UUID: Rendered] = [:]
    private let load: (UUID) -> Drawing?
    private let rendersImages: Bool

    init(rendersImages: Bool, load: @escaping (UUID) -> Drawing?) {
        self.rendersImages = rendersImages
        self.load = load
    }

    func rendered(for id: UUID) -> Rendered {
        if let cached = cache[id] { return cached }
        let rendered = render(load(id))
        cache[id] = rendered
        return rendered
    }

    func invalidate() {
        cache.removeAll()
    }

    static func exportPNG(_ drawing: Drawing) -> Data? {
        let provider = DrawingImageProvider(rendersImages: true) { _ in drawing }
        guard let image = provider.rendered(for: drawing.id).image else { return nil }
        #if os(iOS)
        return image.pngData()
        #else
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        return NSBitmapImageRep(cgImage: cgImage).representation(using: .png, properties: [:])
        #endif
    }

    private func render(_ drawing: Drawing?) -> Rendered {
        let height = CGFloat(drawing?.height ?? Drawing.defaultHeight)
        guard let drawing,
              let strokes = try? PKDrawing(data: drawing.strokeData),
              !strokes.strokes.isEmpty else {
            return Rendered(image: nil, height: height, isEmpty: true)
        }
        guard rendersImages else {
            return Rendered(image: nil, height: height, isEmpty: false)
        }
        // Crop to the strokes (plus a margin); the layout fragment scales it into the line.
        let bounds = strokes.bounds.insetBy(dx: -8, dy: -8)
        return Rendered(image: strokes.image(from: bounds, scale: 2), height: height, isEmpty: false)
    }
}
