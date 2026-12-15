import JustClipDomain

#if os(iOS)
import UIKit
typealias PlatformFont = UIFont
typealias PlatformColor = UIColor
#else
import AppKit
typealias PlatformFont = NSFont
typealias PlatformColor = NSColor
#endif

/// Turns the markdown in a text storage into rendered styling and hides the syntax.
///
/// Scaffold version: it hides markup by making it tiny and transparent, and restyles
/// the whole page on every edit. Next steps for the editor milestone:
///  - restyle only the edited paragraphs (`MarkdownParser.parse(_:in:)` already supports it),
///  - draw checkboxes and bullets as glyphs instead of showing `- [ ]` / `-`,
///  - draw drawing lines as inline PencilKit canvases (text attachments / view providers),
///  - replace the tiny-font trick with real hiding in the TextKit 2 layout.
@MainActor
enum MarkdownStyler {
    #if os(iOS)
    static let bodySize: CGFloat = 17
    #else
    static let bodySize: CGFloat = 14
    #endif

    static var bodyFont: PlatformFont { .systemFont(ofSize: bodySize) }

    static var baseAttributes: [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 4
        paragraph.paragraphSpacing = 6
        return [.font: bodyFont, .foregroundColor: PlatformColor.label, .paragraphStyle: paragraph]
    }

    static func style(_ storage: NSTextStorage) {
        let fullRange = NSRange(location: 0, length: storage.length)
        storage.beginEditing()
        defer { storage.endEditing() }
        storage.setAttributes(baseAttributes, range: fullRange)

        for token in MarkdownParser.parse(storage.string) {
            let content = NSRange(token.content)
            switch token.kind {
            case .heading(let level):
                storage.addAttribute(.font, value: headingFont(level: level), range: content)
                hide(token.syntax, in: storage)
            case .bold:
                addTrait(.bold, to: content, in: storage)
                hide(token.syntax, in: storage)
            case .italic:
                addTrait(.italic, to: content, in: storage)
                hide(token.syntax, in: storage)
            case .code:
                storage.addAttributes([
                    .font: PlatformFont.monospacedSystemFont(ofSize: bodySize - 2, weight: .regular),
                    .backgroundColor: PlatformColor.secondarySystemFill,
                ], range: content)
                hide(token.syntax, in: storage)
            case .link(let destination):
                if let url = URL(string: destination) {
                    storage.addAttribute(.link, value: url, range: content)
                }
                hide(token.syntax, in: storage)
            case .quote:
                storage.addAttribute(.foregroundColor, value: PlatformColor.secondaryLabel, range: content)
                hide(token.syntax, in: storage)
            case .checkbox(let isChecked):
                // Marker stays visible (dimmed) until it's drawn as a tappable glyph.
                dim(token.syntax, in: storage)
                if isChecked {
                    storage.addAttributes([
                        .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                        .foregroundColor: PlatformColor.secondaryLabel,
                    ], range: content)
                }
            case .bullet:
                dim(token.syntax, in: storage)
            case .drawing:
                // Placeholder until drawings render inline.
                dim(token.syntax, in: storage)
            }
        }
    }

    // MARK: - Helpers

    private static func headingFont(level: Int) -> PlatformFont {
        let scale: [CGFloat] = [1.6, 1.35, 1.2, 1.1, 1.05, 1.0]
        return .systemFont(ofSize: bodySize * scale[min(max(level, 1), 6) - 1], weight: .bold)
    }

    private static func hide(_ ranges: [Range<Int>], in storage: NSTextStorage) {
        for range in ranges {
            storage.addAttributes([
                .font: PlatformFont.systemFont(ofSize: 0.01),
                .foregroundColor: PlatformColor.clear,
            ], range: NSRange(range))
        }
    }

    private static func dim(_ ranges: [Range<Int>], in storage: NSTextStorage) {
        for range in ranges {
            storage.addAttribute(.foregroundColor, value: PlatformColor.tertiaryLabel, range: NSRange(range))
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
}

#if os(macOS)
private extension NSColor {
    static var label: NSColor { .labelColor }
    static var secondaryLabel: NSColor { .secondaryLabelColor }
    static var tertiaryLabel: NSColor { .tertiaryLabelColor }
    static var secondarySystemFill: NSColor { .quaternarySystemFill }
}
#endif
