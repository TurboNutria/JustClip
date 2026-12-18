import JustClipDomain

#if os(iOS)
import UIKit
typealias PlatformFont = UIFont
typealias PlatformImage = UIImage
typealias TextStorageEditActions = NSTextStorage.EditActions
#else
import AppKit
typealias PlatformFont = NSFont
typealias PlatformImage = NSImage
typealias TextStorageEditActions = NSTextStorageEditActions
#endif

extension NSAttributedString.Key {
    /// A ``BlockDecoration`` on every character of a paragraph that gets drawn decoration
    /// (bullet, checkbox, quote bar, drawing). Read by ``MarkdownLayoutFragment``.
    nonisolated static let markdownBlock = NSAttributedString.Key("justclip.markdownBlock")
    /// Marks markdown syntax that's hidden from view.
    nonisolated static let markdownSyntax = NSAttributedString.Key("justclip.markdownSyntax")
}

/// What a paragraph's layout fragment draws besides its text.
///
/// Built on the main actor by the styler, then only read (from whatever thread
/// TextKit draws on), hence `@unchecked Sendable`.
nonisolated final class BlockDecoration: NSObject, @unchecked Sendable {
    enum Kind: Equatable {
        case bullet
        case checkbox(isChecked: Bool)
        case quote
        case drawing(id: UUID)
        /// A picture; `drawingImage` holds it and `drawingHeight` its display height.
        case image(id: UUID)
    }

    let kind: Kind
    /// UTF-16 length of the hidden marker at the start of the paragraph.
    let markerLength: Int
    /// Checkbox symbol, pre-tinted.
    let glyph: PlatformImage?
    /// Rendered strokes for drawing paragraphs (macOS). On iOS a live canvas sits on
    /// top of the paragraph instead, so this stays nil there.
    let drawingImage: PlatformImage?
    let drawingHeight: CGFloat
    /// True while a drawing has no strokes; the fragment then draws a dashed placeholder.
    let isEmptyDrawing: Bool

    init(
        kind: Kind,
        markerLength: Int,
        glyph: PlatformImage? = nil,
        drawingImage: PlatformImage? = nil,
        drawingHeight: CGFloat = 0,
        isEmptyDrawing: Bool = false
    ) {
        self.kind = kind
        self.markerLength = markerLength
        self.glyph = glyph
        self.drawingImage = drawingImage
        self.drawingHeight = drawingHeight
        self.isEmptyDrawing = isEmptyDrawing
    }

    override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? BlockDecoration else { return false }
        return kind == other.kind && markerLength == other.markerLength
            && drawingImage === other.drawingImage && drawingHeight == other.drawingHeight
            && isEmptyDrawing == other.isEmptyDrawing
    }
}

/// Turns markdown into rendered styling. The syntax stays in the text, but hidden.
///
/// Runs inside `NSTextStorage` processing on every edit, for the edited paragraphs only.
/// Block markers (`- `, `- [ ] `, `> `, drawing lines) are hidden and replaced by
/// decorations that ``MarkdownLayoutFragment`` draws.
@MainActor
struct MarkdownStyler {
    #if os(iOS)
    static let bodySize: CGFloat = 17
    #else
    static let bodySize: CGFloat = 14
    #endif
    static let listIndent: CGFloat = 28
    static let quoteIndent: CGFloat = 18

    var drawingImages: DrawingImageProvider?
    var pageImages: PageImageProvider?
    /// Width of the text column, so images get the right height. Set by the editor.
    var columnWidth: CGFloat = 560
    /// The page's colour, used for checked boxes, bold text and links.
    var accentColor: PlatformColor = .systemBlue

    static var bodyFont: PlatformFont { .systemFont(ofSize: bodySize) }

    static var baseParagraphStyle: NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 4
        style.paragraphSpacing = 6
        return style
    }

    var ink: PlatformColor = .label

    var baseAttributes: [NSAttributedString.Key: Any] {
        [.font: Self.bodyFont, .foregroundColor: ink, .paragraphStyle: Self.baseParagraphStyle]
    }

    /// Restyles every paragraph touched by `range`.
    func style(_ storage: NSTextStorage, paragraphsIn range: NSRange) {
        let ns = storage.string as NSString
        let clamped = NSRange(location: min(range.location, ns.length), length: min(range.length, ns.length - min(range.location, ns.length)))
        let paragraphs = ns.paragraphRange(for: clamped)
        guard paragraphs.length > 0 else { return }

        storage.setAttributes(baseAttributes, range: paragraphs)

        for token in MarkdownParser.editorTokens(in: storage.string, editedRange: paragraphs) {
            let content = NSRange(token.content)
            switch token.kind {
            case .heading(let level):
                storage.addAttribute(.font, value: Self.headingFont(level: level), range: content)
                let style = Self.paragraphStyle { $0.paragraphSpacingBefore = 6 }
                storage.addAttribute(.paragraphStyle, value: style, range: ns.paragraphRange(for: content))
            case .bold:
                Self.addTrait(.bold, to: content, in: storage)
                storage.addAttribute(.foregroundColor, value: accentColor, range: content)
            case .italic:
                Self.addTrait(.italic, to: content, in: storage)
            case .codeBlock(let language, let isFence):
                guard content.length > 0 else { continue }
                storage.addAttributes([
                    .font: PlatformFont.monospacedSystemFont(ofSize: Self.bodySize - 2, weight: isFence ? .medium : .regular),
                    .foregroundColor: isFence ? accentColor : ink,
                    .backgroundColor: PlatformColor.secondarySystemFill,
                    .paragraphStyle: Self.paragraphStyle { $0.paragraphSpacing = 0 },
                ], range: content)
                if !isFence, language.lowercased() == "json" {
                    highlightJSON(in: storage, range: content)
                }
            case .code:
                storage.addAttributes([
                    .font: PlatformFont.monospacedSystemFont(ofSize: Self.bodySize - 2, weight: .regular),
                    .backgroundColor: PlatformColor.secondarySystemFill,
                ], range: content)
            case .link(let destination):
                if let url = URL(string: destination) {
                    storage.addAttributes(Self.linkAttributes(accent: accentColor).merging([.link: url]) { $1 }, range: content)
                }
            case .quote:
                storage.addAttribute(.foregroundColor, value: ink.withAlphaComponent(0.7), range: content)
                decorate(token, as: .quote, indent: Self.quoteIndent, in: storage)
            case .bullet:
                decorate(token, as: .bullet, indent: Self.listIndent(for: token, in: ns), in: storage)
            case .checkbox(let isChecked):
                if isChecked {
                    storage.addAttributes([
                        .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                        .foregroundColor: ink.withAlphaComponent(0.7),
                    ], range: content)
                }
                decorate(token, as: .checkbox(isChecked: isChecked), indent: Self.listIndent(for: token, in: ns), in: storage)
            case .image(let id):
                decorateImage(token, id: id, in: storage)
            case .drawing(let id):
                decorateDrawing(token, id: id, in: storage)
            }
            Self.hide(token.syntax, in: storage)
        }
    }

    private static let jsonValue = try! NSRegularExpression(
        pattern: #"("(?:[^"\\]|\\.)*")(?=\s*:)|"(?:[^"\\]|\\.)*"|\b(?:true|false|null)\b|-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?"#
    )

    private func highlightJSON(in storage: NSTextStorage, range: NSRange) {
        let source = storage.string as NSString
        for match in Self.jsonValue.matches(in: storage.string, range: range) {
            let color: PlatformColor
            if match.range(at: 1).location != NSNotFound {
                color = .systemBlue
            } else if source.character(at: match.range.location) == 34 {
                color = ink
            } else {
                color = .systemPurple
            }
            storage.addAttribute(.foregroundColor, value: color, range: match.range)
        }
    }

    // MARK: - Decorations

    private func decorate(_ token: MarkdownToken, as kind: BlockDecoration.Kind, indent: CGFloat, in storage: NSTextStorage) {
        guard let marker = token.syntax.first else { return }
        let paragraph = (storage.string as NSString).paragraphRange(for: NSRange(marker))
        var glyph: PlatformImage?
        if case .checkbox(let isChecked) = kind {
            glyph = Self.checkboxGlyph(isChecked: isChecked, accent: accentColor)
        }
        let decoration = BlockDecoration(kind: kind, markerLength: marker.count, glyph: glyph)
        let style = Self.paragraphStyle {
            $0.firstLineHeadIndent = indent
            $0.headIndent = indent
            // An item with no text yet is only hidden markup (shrunk to nothing), so
            // without this its line collapses and the glyph gets clipped.
            $0.minimumLineHeight = max($0.minimumLineHeight, Self.bodyLineHeight)
        }
        storage.addAttributes([.markdownBlock: decoration, .paragraphStyle: style], range: paragraph)
    }

    /// Natural line height of the body font.
    private static var bodyLineHeight: CGFloat {
        let font = bodyFont
        return ceil(font.ascender - font.descender + font.leading)
    }

    private func decorateImage(_ token: MarkdownToken, id: UUID, in storage: NSTextStorage) {
        let paragraph = (storage.string as NSString).paragraphRange(for: NSRange(token.content))
        let loaded = pageImages?.image(for: id)
        // Until a synced image arrives, a placeholder box holds its place.
        let height = loaded.map { CGFloat($0.record.displayHeight(forWidth: Double(columnWidth))) } ?? 120
        let decoration = BlockDecoration(
            kind: .image(id: id),
            markerLength: token.content.count,
            drawingImage: loaded?.picture,
            drawingHeight: height,
            isEmptyDrawing: loaded?.picture == nil
        )
        let style = Self.paragraphStyle {
            $0.minimumLineHeight = height + 12
            $0.maximumLineHeight = height + 12
            $0.lineSpacing = 0
        }
        storage.addAttributes([.markdownBlock: decoration, .paragraphStyle: style], range: paragraph)
    }

    private func decorateDrawing(_ token: MarkdownToken, id: UUID, in storage: NSTextStorage) {
        let paragraph = (storage.string as NSString).paragraphRange(for: NSRange(token.content))
        let rendered = drawingImages?.rendered(for: id)
        let height = rendered?.height ?? CGFloat(Drawing.defaultHeight)
        let decoration = BlockDecoration(
            kind: .drawing(id: id),
            markerLength: token.content.count,
            drawingImage: rendered?.image,
            drawingHeight: height,
            isEmptyDrawing: rendered?.isEmpty ?? true
        )
        let style = Self.paragraphStyle {
            $0.minimumLineHeight = height + 12
            $0.maximumLineHeight = height + 12
            $0.lineSpacing = 0
        }
        storage.addAttributes([.markdownBlock: decoration, .paragraphStyle: style], range: paragraph)
    }

    // MARK: - Helpers

    /// How links look: the page's colour, underlined. The text views get the same
    /// attributes as `linkTextAttributes`, which otherwise override the storage's.
    static func linkAttributes(accent: PlatformColor) -> [NSAttributedString.Key: Any] {
        [.foregroundColor: accent, .underlineStyle: NSUnderlineStyle.single.rawValue]
    }

    private static func paragraphStyle(_ configure: (NSMutableParagraphStyle) -> Void) -> NSParagraphStyle {
        let style = baseParagraphStyle.mutableCopy() as! NSMutableParagraphStyle
        configure(style)
        return style
    }

    /// Two spaces (or one tab) of leading whitespace per nesting level.
    private static func listIndent(for token: MarkdownToken, in ns: NSString) -> CGFloat {
        guard let marker = token.syntax.first else { return listIndent }
        let markerText = ns.substring(with: NSRange(marker))
        let spaces = markerText.prefix { $0 == " " || $0 == "\t" }
            .reduce(0) { $0 + ($1 == "\t" ? 2 : 1) }
        return listIndent * CGFloat(1 + spaces / 2)
    }

    private static func headingFont(level: Int) -> PlatformFont {
        let scale: [CGFloat] = [1.6, 1.35, 1.2, 1.1, 1.05, 1.0]
        return .systemFont(ofSize: bodySize * scale[min(max(level, 1), 6) - 1], weight: .bold)
    }

    /// Hides markup by shrinking it to nothing. The characters stay in the text so
    /// ranges, undo and copy-as-markdown keep working.
    private static func hide(_ ranges: [Range<Int>], in storage: NSTextStorage) {
        for range in ranges {
            storage.addAttributes([
                .font: PlatformFont.systemFont(ofSize: 0.01),
                .foregroundColor: PlatformColor.clear,
                .markdownSyntax: true,
            ], range: NSRange(range))
        }
    }

    private enum Trait { case bold, italic }

    /// Adds bold/italic on top of whatever font is already there (so headings stay big).
    private static func addTrait(_ trait: Trait, to range: NSRange, in storage: NSTextStorage) {
        storage.enumerateAttribute(.font, in: range) { value, subrange, _ in
            let font = value as? PlatformFont ?? bodyFont
            #if os(iOS)
            let symbolic: UIFontDescriptor.SymbolicTraits = trait == .bold ? .traitBold : .traitItalic
            let descriptor = font.fontDescriptor.withSymbolicTraits(font.fontDescriptor.symbolicTraits.union(symbolic))
            let updated = descriptor.map { UIFont(descriptor: $0, size: font.pointSize) } ?? font
            #else
            let symbolic: NSFontDescriptor.SymbolicTraits = trait == .bold ? .bold : .italic
            let descriptor = font.fontDescriptor.withSymbolicTraits(font.fontDescriptor.symbolicTraits.union(symbolic))
            let updated = NSFont(descriptor: descriptor, size: font.pointSize) ?? font
            #endif
            storage.addAttribute(.font, value: updated, range: subrange)
        }
    }

    private static func checkboxGlyph(isChecked: Bool, accent: PlatformColor) -> PlatformImage? {
        let name = isChecked ? "checkmark.circle.fill" : "circle"
        #if os(iOS)
        let configuration = UIImage.SymbolConfiguration(pointSize: bodySize, weight: .regular)
        let color: UIColor = isChecked ? accent : .tertiaryLabel
        return UIImage(systemName: name, withConfiguration: configuration)?
            .withTintColor(color, renderingMode: .alwaysOriginal)
        #else
        let color: NSColor = isChecked ? accent : .tertiaryLabelColor
        let configuration = NSImage.SymbolConfiguration(pointSize: bodySize, weight: .regular)
            .applying(.init(paletteColors: [color]))
        return NSImage(systemSymbolName: name, accessibilityDescription: isChecked ? String(localized: "Checked") : String(localized: "Unchecked"))?
            .withSymbolConfiguration(configuration)
        #endif
    }
}

#if os(macOS)
nonisolated extension NSColor {
    static var label: NSColor { .labelColor }
    static var secondaryLabel: NSColor { .secondaryLabelColor }
    static var tertiaryLabel: NSColor { .tertiaryLabelColor }
    static var secondarySystemFill: NSColor { .quaternarySystemFill }
}
#endif
