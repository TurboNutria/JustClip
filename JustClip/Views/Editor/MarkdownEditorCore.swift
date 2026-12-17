import JustClipDomain

#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// The TextKit 2 plumbing shared by the iOS and macOS editors.
///
/// - Restyles only the paragraphs that changed, from inside text storage processing.
/// - Hands TextKit a ``MarkdownLayoutFragment`` for every paragraph, which draws decorations.
/// - Hit-tests checkboxes and drawings.
@MainActor
final class MarkdownEditorCore: NSObject {
    enum Hit: Equatable {
        /// `location` is the UTF-16 offset of the checkbox's line.
        case checkbox(location: Int)
        case drawing(id: UUID)
    }

    let drawingImages: DrawingImageProvider
    private var styler: MarkdownStyler
    private var blocks: [CodeBlock] = []

    func isInCodeBlock(at location: Int) -> Bool {
        blocks.contains { NSLocationInRange(location, $0.range) }
    }

    var ink: PlatformColor {
        get { styler.ink }
        set { styler.ink = newValue }
    }

    var typingAttributes: [NSAttributedString.Key: Any] { styler.baseAttributes }

    /// The page's colour. Setting it doesn't restyle; call `restyleAll` afterwards.
    var accentColor: PlatformColor {
        get { styler.accentColor }
        set { styler.accentColor = newValue }
    }

    let pageImages: PageImageProvider

    init(drawingImages: DrawingImageProvider, pageImages: PageImageProvider) {
        self.drawingImages = drawingImages
        self.pageImages = pageImages
        styler = MarkdownStyler(drawingImages: drawingImages)
        styler.pageImages = pageImages
    }

    /// Width of the text column. Images are sized from it, so a change restyles them.
    var columnWidth: CGFloat {
        get { styler.columnWidth }
        set { styler.columnWidth = newValue }
    }

    func attach(to storage: NSTextStorage, layoutManager: NSTextLayoutManager?) {
        storage.delegate = self
        layoutManager?.delegate = self
    }

    /// Restyles the whole page. Needed after drawings re-render; normal edits restyle themselves.
    func restyleAll(_ storage: NSTextStorage) {
        storage.beginEditing()
        styler.style(storage, paragraphsIn: NSRange(location: 0, length: storage.length))
        storage.endEditing()
    }

    /// What's at `point`, in text-container coordinates.
    func hit(at point: CGPoint, in layoutManager: NSTextLayoutManager) -> Hit? {
        guard let fragment = layoutManager.textLayoutFragment(for: point) as? MarkdownLayoutFragment,
              let decoration = fragment.decoration else { return nil }
        let local = CGPoint(
            x: point.x - fragment.layoutFragmentFrame.minX,
            y: point.y - fragment.layoutFragmentFrame.minY
        )

        switch decoration.kind {
        case .checkbox:
            // Generous target: the glyph plus some padding, which is easier to hit with a finger.
            guard let frame = fragment.glyphFrame, frame.insetBy(dx: -10, dy: -8).contains(local),
                  let location = offset(of: fragment, in: layoutManager) else { return nil }
            return .checkbox(location: location)
        case .drawing(let id):
            guard let frame = fragment.drawingFrame, frame.contains(local) else { return nil }
            return .drawing(id: id)
        case .image:
            return nil
        case .bullet, .quote:
            return nil
        }
    }

    private func offset(of fragment: NSTextLayoutFragment, in layoutManager: NSTextLayoutManager) -> Int? {
        guard let storage = layoutManager.textContentManager as? NSTextContentStorage else { return nil }
        return storage.offset(from: storage.documentRange.location, to: fragment.rangeInElement.location)
    }
}

extension MarkdownEditorCore: @preconcurrency NSTextStorageDelegate {
    func textStorage(
        _ textStorage: NSTextStorage,
        didProcessEditing editedMask: TextStorageEditActions,
        range editedRange: NSRange,
        changeInLength delta: Int
    ) {
        // Attribute-only edits are our own styling; restyling them again would loop.
        guard editedMask.contains(.editedCharacters) else { return }
        // A fence edit can change the interpretation of distant paragraphs.
        let current = CodeBlock.blocks(in: textStorage.string)
        let changedFences = current.map(\.language) != blocks.map(\.language) || current.contains { block in
            let inside = editedRange.location >= block.body.location && NSMaxRange(editedRange) <= NSMaxRange(block.body)
            return !inside && NSIntersectionRange(block.range, editedRange).length > 0
        }
        blocks = current
        let range = changedFences ? NSRange(location: 0, length: textStorage.length) : editedRange
        styler.style(textStorage, paragraphsIn: range)
    }
}

extension MarkdownEditorCore: @preconcurrency NSTextLayoutManagerDelegate {
    func textLayoutManager(
        _ textLayoutManager: NSTextLayoutManager,
        textLayoutFragmentFor location: any NSTextLocation,
        in textElement: NSTextElement
    ) -> NSTextLayoutFragment {
        MarkdownLayoutFragment(textElement: textElement, range: textElement.elementRange)
    }
}
