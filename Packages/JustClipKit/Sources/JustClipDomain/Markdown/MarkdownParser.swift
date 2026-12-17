import Foundation

/// A styled run found by ``MarkdownParser``.
///
/// Ranges are UTF-16 offsets into the whole text, so the editor can use them as
/// `NSRange`s directly on both UIKit and AppKit.
public struct MarkdownToken: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case heading(level: Int)
        case bold
        case italic
        case codeBlock(language: String, isFence: Bool)
        case code
        case link(destination: String)
        case bullet
        case checkbox(isChecked: Bool)
        case quote
        case drawing(id: UUID)
        case image(id: UUID)
    }

    public let kind: Kind
    /// The visible content the style applies to.
    public let content: Range<Int>
    /// Markup characters around the content. The editor hides these.
    public let syntax: [Range<Int>]

    public init(kind: Kind, content: Range<Int>, syntax: [Range<Int>]) {
        self.kind = kind
        self.content = content
        self.syntax = syntax
    }
}

/// A small, line-based markdown parser for the live editor.
///
/// Fence matching uses the entire note. Inline markup and list parsing only
/// run on the requested paragraphs outside code blocks.
public enum MarkdownParser {

    /// Parses the full text.
    public static func parse(_ text: String) -> [MarkdownToken] {
        let ns = text as NSString
        return parse(text, in: NSRange(location: 0, length: ns.length))
    }

    /// Parses only the lines that intersect `range` (for incremental restyling while typing).
    public static func parse(_ text: String, in range: NSRange) -> [MarkdownToken] {
        let ns = text as NSString
        var tokens: [MarkdownToken] = []
        let paragraphs = ns.paragraphRange(for: range)
        var blocks = CodeBlock.blocks(in: text)[...]
        ns.enumerateSubstrings(in: paragraphs, options: [.byLines, .substringNotRequired]) { _, lineRange, _, _ in
            while let first = blocks.first, NSMaxRange(first.range) <= lineRange.location { blocks.removeFirst() }
            if let block = blocks.first, NSLocationInRange(lineRange.location, block.range) {
                let isFence = lineRange.location == block.range.location || NSMaxRange(lineRange) == NSMaxRange(block.range)
                tokens.append(MarkdownToken(kind: .codeBlock(language: block.language, isFence: isFence),
                                            content: Range(lineRange)!, syntax: []))
            } else {
                tokens.append(contentsOf: parseLine(ns, lineRange: lineRange))
            }
        }
        return tokens
    }

    private static let linkDetector = try! NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    /// Bare URLs are interactive in the editor without becoming Markdown syntax.
    public static func editorTokens(in text: String, editedRange: NSRange) -> [MarkdownToken] {
        let paragraphs = (text as NSString).paragraphRange(for: editedRange)
        var tokens = parse(text, in: paragraphs)
        var visible = IndexSet(integersIn: Range(paragraphs)!)
        for token in tokens {
            for marker in token.syntax { visible.remove(integersIn: marker) }
            switch token.kind {
            case .code, .codeBlock, .link:
                visible.remove(integersIn: token.content)
            default:
                break
            }
        }
        // Markdown delimiters can prevent detection of other URLs on the same line.
        for span in visible.rangeView {
            for match in linkDetector.matches(in: text, range: NSRange(span)) {
                guard let url = match.url, let scheme = url.scheme?.lowercased(),
                      scheme == "http" || scheme == "https", let range = Range(match.range) else { continue }
                tokens.append(MarkdownToken(kind: .link(destination: url.absoluteString), content: range, syntax: []))
            }
        }
        return tokens
    }

    /// One line with markdown syntax removed. Used for page titles and previews.
    public static func plainText(of line: String) -> String {
        let ns = line as NSString
        var hidden = IndexSet()
        for token in parseLine(ns, lineRange: NSRange(location: 0, length: ns.length)) {
            if case .drawing = token.kind { return "" }
            if case .image = token.kind { return "" }
            for range in token.syntax { hidden.insert(integersIn: range) }
        }
        var result = ""
        var location = 0
        for range in hidden.rangeView {
            result += ns.substring(with: NSRange(location: location, length: range.lowerBound - location))
            location = range.upperBound
        }
        result += ns.substring(from: location)
        return result.trimmingCharacters(in: .whitespaces)
    }

    // MARK: - Lines

    private static func parseLine(_ ns: NSString, lineRange: NSRange) -> [MarkdownToken] {
        let line = ns.substring(with: lineRange)
        let offset = lineRange.location

        if let id = DrawingReference.drawingID(in: line) {
            let full = offset..<(offset + lineRange.length)
            return [MarkdownToken(kind: .drawing(id: id), content: full, syntax: [full])]
        }
        if let id = ImageReference.imageID(in: line) {
            let full = offset..<(offset + lineRange.length)
            return [MarkdownToken(kind: .image(id: id), content: full, syntax: [full])]
        }

        var tokens: [MarkdownToken] = []
        var inlineStart = 0

        if let block = blockToken(in: line, offset: offset) {
            tokens.append(block)
            inlineStart = (block.syntax.first?.upperBound ?? offset) - offset
        }

        tokens.append(contentsOf: inlineTokens(in: line, from: inlineStart, offset: offset))
        return tokens
    }

    private static let blockRules: [(NSRegularExpression, @Sendable (NSTextCheckingResult, NSString) -> MarkdownToken.Kind)] = [
        (regex(#"^(#{1,6} )(.*)$"#), { match, _ in .heading(level: match.range(at: 1).length - 1) }),
        (regex(#"^(\s*[-*] \[([ xX])\] )(.*)$"#), { match, line in
            .checkbox(isChecked: line.substring(with: match.range(at: 2)).lowercased() == "x")
        }),
        (regex(#"^(\s*[-*] )(.*)$"#), { _, _ in .bullet }),
        (regex(#"^(> ?)(.*)$"#), { _, _ in .quote }),
    ]

    private static func blockToken(in line: String, offset: Int) -> MarkdownToken? {
        let ns = line as NSString
        let whole = NSRange(location: 0, length: ns.length)
        for (expression, kind) in blockRules {
            guard let match = expression.firstMatch(in: line, range: whole) else { continue }
            let marker = match.range(at: 1)
            let content = match.range(at: match.numberOfRanges - 1)
            return MarkdownToken(
                kind: kind(match, ns),
                content: shifted(content, by: offset),
                syntax: [shifted(marker, by: offset)]
            )
        }
        return nil
    }

    // MARK: - Inline

    private static let codeRule = regex(#"(`)([^`\n]+)(`)"#)
    private static let boldRule = regex(#"(\*\*|__)(?=\S)(.+?)(?<=\S)(\1)"#)
    private static let italicRule = regex(#"(?<![*_\w])([*_])(?=[^\s*_])(.+?)(?<=[^\s*_])(\1)(?![*_\w])"#)
    private static let linkRule = regex(#"(\[)([^\]\n]+)(\]\()([^)\s]+)(\))"#)

    private static func inlineTokens(in line: String, from start: Int, offset: Int) -> [MarkdownToken] {
        let ns = line as NSString
        guard start < ns.length else { return [] }
        let searchRange = NSRange(location: start, length: ns.length - start)
        var tokens: [MarkdownToken] = []
        // Text inside code spans is literal, so nothing else may match there.
        var claimed = IndexSet()

        for match in codeRule.matches(in: line, range: searchRange) {
            tokens.append(simpleToken(.code, match, offset))
            claimed.insert(integersIn: Range(match.range)!)
        }

        for match in linkRule.matches(in: line, range: searchRange) where !claimed.intersects(integersIn: Range(match.range)!) {
            let destination = ns.substring(with: match.range(at: 4))
            tokens.append(MarkdownToken(
                kind: .link(destination: destination),
                content: shifted(match.range(at: 2), by: offset),
                syntax: [
                    shifted(match.range(at: 1), by: offset),
                    shifted(NSUnionRange(match.range(at: 3), match.range(at: 5)), by: offset),
                ]
            ))
            claimed.insert(integersIn: Range(match.range(at: 3))!.lowerBound..<Range(match.range(at: 5))!.upperBound)
        }

        for (rule, kind) in [(boldRule, MarkdownToken.Kind.bold), (italicRule, .italic)] {
            for match in rule.matches(in: line, range: searchRange) where !claimed.intersects(integersIn: Range(match.range)!) {
                tokens.append(simpleToken(kind, match, offset))
                // Claim only the markers so `***both***` style nesting still works for italic.
                claimed.insert(integersIn: Range(match.range(at: 1))!)
                claimed.insert(integersIn: Range(match.range(at: 3))!)
            }
        }
        return tokens.sorted { $0.content.lowerBound < $1.content.lowerBound }
    }

    /// Token for a rule shaped `(open)(content)(close)`.
    private static func simpleToken(_ kind: MarkdownToken.Kind, _ match: NSTextCheckingResult, _ offset: Int) -> MarkdownToken {
        MarkdownToken(
            kind: kind,
            content: shifted(match.range(at: 2), by: offset),
            syntax: [shifted(match.range(at: 1), by: offset), shifted(match.range(at: 3), by: offset)]
        )
    }

    // MARK: - Helpers

    private static func regex(_ pattern: String) -> NSRegularExpression {
        // Patterns are compile-time constants, so a failure here is a programmer error.
        try! NSRegularExpression(pattern: pattern)
    }

    private static func shifted(_ range: NSRange, by offset: Int) -> Range<Int> {
        (range.location + offset)..<(range.location + range.length + offset)
    }
}
