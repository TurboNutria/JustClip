#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Draws a paragraph's text plus its ``BlockDecoration``: a bullet, a checkbox,
/// a quote bar, or a drawing in place of the (hidden) drawing reference line.
nonisolated final class MarkdownLayoutFragment: NSTextLayoutFragment {
    static let glyphSize: CGFloat = 20

    var decoration: BlockDecoration? {
        guard let paragraph = textElement as? NSTextParagraph,
              paragraph.attributedString.length > 0 else { return nil }
        return paragraph.attributedString.attribute(.markdownBlock, at: 0, effectiveRange: nil) as? BlockDecoration
    }

    /// Where the bullet or checkbox goes, in this fragment's coordinates. Shared with hit testing.
    var glyphFrame: CGRect? {
        guard let decoration, let line = textLineFragments.first else { return nil }
        switch decoration.kind {
        case .bullet, .checkbox:
            // Left of the first visible character, vertically centred on the first line.
            let textStart = line.locationForCharacter(at: min(decoration.markerLength, line.characterRange.upperBound))
            let bounds = line.typographicBounds
            let size = Self.glyphSize
            return CGRect(
                x: bounds.minX + textStart.x - size - 6,
                y: bounds.midY - size / 2,
                width: size,
                height: size
            )
        case .quote, .drawing, .image:
            return nil
        }
    }

    /// The drawing's box, in this fragment's coordinates. Spans the text column,
    /// since the fragment itself is only as wide as the (hidden) reference text.
    var drawingFrame: CGRect? {
        guard let decoration, let line = textLineFragments.first else { return nil }
        switch decoration.kind {
        case .drawing, .image: break
        default: return nil
        }
        return CGRect(
            x: 0,
            y: line.typographicBounds.minY + 6,
            width: max(columnWidth - 2 * layoutFragmentFrame.minX, 0),
            height: decoration.drawingHeight
        )
    }

    /// Width of the text container. The fragment's own frame starts at the paragraph's
    /// indent and is only as wide as its text.
    private var columnWidth: CGFloat {
        textLayoutManager?.textContainer?.size.width ?? layoutFragmentFrame.maxX
    }

    override var renderingSurfaceBounds: CGRect {
        // Decorations live outside the text's own bounds: glyphs in the indent to the
        // left (negative x), drawings across the whole column.
        let column = CGRect(
            x: -layoutFragmentFrame.minX,
            y: 0,
            width: max(columnWidth, layoutFragmentFrame.maxX),
            height: layoutFragmentFrame.height
        )
        var bounds = super.renderingSurfaceBounds.union(column)
        // The glyph is centred on the first line and can be taller than it.
        if let glyphFrame { bounds = bounds.union(glyphFrame) }
        return bounds
    }

    override func draw(at point: CGPoint, in context: CGContext) {
        guard let decoration else {
            super.draw(at: point, in: context)
            return
        }
        switch decoration.kind {
        case .bullet:
            super.draw(at: point, in: context)
            guard let frame = glyphFrame?.offsetBy(dx: point.x, dy: point.y) else { return }
            let dot = CGRect(x: frame.midX - 3, y: frame.midY - 3, width: 6, height: 6)
            context.setFillColor(PlatformColor.secondaryLabel.cgColor)
            context.fillEllipse(in: dot)
        case .checkbox:
            super.draw(at: point, in: context)
            guard let glyph = decoration.glyph, let frame = glyphFrame?.offsetBy(dx: point.x, dy: point.y) else { return }
            Self.drawImage(glyph, in: frame, context: context)
        case .quote:
            super.draw(at: point, in: context)
            // The fragment starts at the quote's indent; the bar goes in the indent, left of the text.
            let bar = CGRect(x: point.x - MarkdownStyler.quoteIndent + 4, y: point.y + 2, width: 3, height: layoutFragmentFrame.height - 4)
            context.setFillColor(PlatformColor.tertiaryLabel.cgColor)
            context.fill(bar)
        case .drawing:
            // The reference text is hidden, so only the drawing is drawn.
            guard let frame = drawingFrame?.offsetBy(dx: point.x, dy: point.y) else { return }
            if let image = decoration.drawingImage {
                Self.drawImage(image, in: Self.aspectFit(image.size, in: frame), context: context)
            } else if decoration.isEmptyDrawing {
                drawEmptyDrawing(in: frame, context: context)
            }
            // Otherwise (iOS) a live canvas on top of this paragraph shows the strokes.
        case .image:
            guard let frame = drawingFrame?.offsetBy(dx: point.x, dy: point.y) else { return }
            if let image = decoration.drawingImage {
                // Photos and scans get softly rounded corners, like the rest of the system.
                let rect = Self.aspectFit(image.size, in: frame)
                context.saveGState()
                context.addPath(CGPath(roundedRect: rect, cornerWidth: 10, cornerHeight: 10, transform: nil))
                context.clip()
                Self.drawImage(image, in: rect, context: context)
                context.restoreGState()
            } else {
                // Synced text arrived before the picture: hold its place.
                drawEmptyDrawing(in: frame, context: context)
            }
        }
    }

    private func drawEmptyDrawing(in frame: CGRect, context: CGContext) {
        let path = CGPath(roundedRect: frame.insetBy(dx: 1, dy: 1), cornerWidth: 12, cornerHeight: 12, transform: nil)
        context.saveGState()
        context.setStrokeColor(PlatformColor.tertiaryLabel.cgColor)
        context.setLineWidth(1.5)
        context.setLineDash(phase: 0, lengths: [6, 4])
        context.addPath(path)
        context.strokePath()
        context.restoreGState()
    }

    // MARK: - Helpers

    /// Largest rect with `size`'s aspect ratio inside `frame`, aligned top-leading.
    static func aspectFit(_ size: CGSize, in frame: CGRect) -> CGRect {
        guard size.width > 0, size.height > 0 else { return frame }
        let scale = min(frame.width / size.width, frame.height / size.height, 1)
        return CGRect(x: frame.minX, y: frame.minY, width: size.width * scale, height: size.height * scale)
    }

    static func drawImage(_ image: PlatformImage, in rect: CGRect, context: CGContext) {
        #if os(iOS)
        UIGraphicsPushContext(context)
        image.draw(in: rect)
        UIGraphicsPopContext()
        #else
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        NSGraphicsContext.restoreGraphicsState()
        #endif
    }
}
