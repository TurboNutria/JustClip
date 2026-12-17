import Foundation

/// A matched pair of Markdown fences. Unfinished fences leave the rest of the note alone.
public struct CodeBlock: Equatable, Sendable {
    public let range: NSRange
    public let body: NSRange
    public let language: String

    private static let fence = try! NSRegularExpression(pattern: #"(?m)^(`{3,})[ \t]*([\w.+#-]*)[ \t]*$"#)

    public static func blocks(in text: String) -> [CodeBlock] {
        let ns = text as NSString
        guard ns.range(of: "```").location != NSNotFound else { return [] }
        var result: [CodeBlock] = []
        var opening: NSTextCheckingResult?
        for match in fence.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            guard let start = opening else { opening = match; continue }
            guard match.range(at: 2).length == 0,
                  match.range(at: 1).length >= start.range(at: 1).length else { continue }
            let lower = NSMaxRange(ns.lineRange(for: start.range))
            var end = match.range.location
            if end > lower {
                end -= 1
                if end > lower, ns.character(at: end) == 10, ns.character(at: end - 1) == 13 { end -= 1 }
            }
            result.append(CodeBlock(range: NSUnionRange(start.range, match.range),
                                    body: NSRange(lower..<end),
                                    language: ns.substring(with: start.range(at: 2))))
            opening = nil
        }
        return result
    }

    /// Literal code lines for previews, search and speech. Replace the opening
    /// fence with its language and omit the closing fence.
    static func lines(in text: String) -> [(text: String, range: NSRange, literal: Bool)] {
        let ns = text as NSString
        var blocks = blocks(in: text)[...]
        var lines: [(String, NSRange, Bool)] = []
        ns.enumerateSubstrings(in: NSRange(location: 0, length: ns.length), options: .byLines) { line, range, _, _ in
            guard let block = blocks.first, NSLocationInRange(range.location, block.range) else {
                lines.append((line ?? "", range, false))
                return
            }
            if range.location == block.range.location {
                if !block.language.isEmpty {
                    lines.append((block.language.lowercased() == "json" ? "JSON" : block.language, range, true))
                }
            } else if NSMaxRange(range) == NSMaxRange(block.range) {
                blocks.removeFirst()
            } else {
                lines.append((line ?? "", range, true))
            }
        }
        return lines
    }

    private static let signatures: [(String, NSRegularExpression)] = [
        ("swift", #"^(?:import (?:SwiftUI|Foundation|UIKit|AppKit)\b|(?:public |private )?func \w+\s*\()"#),
        ("python", #"^(?:async )?def \w+\s*\([^)]*\)\s*(?:->[^:]+)?:|^#!/[^\n]*python"#),
        ("typescript", #"^(?:export )?(?:interface \w+\s*\{|type \w+\s*=|(?:const|let) \w+:\s*\w+\s*=)"#),
        ("javascript", #"^(?:export )?(?:async )?(?:function \w+\s*\(|(?:const|let|var) \w+\s*=)|^console\.log\("#),
        ("sql", #"(?is)^(?:select\s+.+?\s+from\s+\S|insert\s+into\s+\S|create\s+table\s+\S)"#),
        ("html", #"(?i)^<(?:!doctype html|html|div|body)\b[^>]*>"#),
        ("bash", #"^#!\s*/(?:usr/bin/env |bin/)(?:ba)?sh\b"#)
    ].map { ($0.0, try! NSRegularExpression(pattern: $0.1)) }

    static func recognize(_ source: String) -> String? {
        let text = source.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.first == "{" || text.first == "[" {
            return (try? JSONSerialization.jsonObject(with: Data(text.utf8))) != nil ? "json" : nil
        }
        let range = NSRange(location: 0, length: text.utf16.count)
        return signatures.first { $0.1.firstMatch(in: text, range: range) != nil }?.0
    }

    static func wrappedClip(_ source: String) -> String {
        guard let language = recognize(source), blocks(in: source).isEmpty else { return source }
        return wrap(source, language: language).text
    }

    private static func wrap(_ source: String, language: String) -> (text: String, offset: Int) {
        let longest = source.utf8.split { $0 != UInt8(ascii: "`") }.lazy.map(\.count).max() ?? 0
        let ticks = String(repeating: "`", count: max(3, longest + 1))
        let header = ticks + language + "\n"
        return (header + source + "\n" + ticks, header.utf16.count)
    }

    /// Keep inline pastes and pastes inside an existing block literal.
    public static func paste(_ source: String, replacing selection: NSRange, in text: String) -> MarkdownEditing.Edit? {
        let ns = text as NSString
        guard ns.lineRange(for: selection).location == selection.location,
              NSMaxRange(selection) == ns.length || [10, 13].contains(ns.character(at: NSMaxRange(selection))) else { return nil }
        if let block = blocks(in: text).first(where: { $0.intersects(selection) }) {
            guard block.language.isEmpty, block.body == selection, let language = recognize(source) else { return nil }
            let wrapped = wrap(source, language: language)
            return .init(range: block.range, replacement: wrapped.text,
                         selection: NSRange(location: block.range.location + wrapped.offset + source.utf16.count, length: 0))
        }
        let wrapped = wrappedClip(source)
        guard wrapped != source else { return nil }
        return .init(range: selection, replacement: wrapped,
                     selection: NSRange(location: selection.location + wrapped.utf16.count, length: 0))
    }

    private func intersects(_ selection: NSRange) -> Bool {
        (selection.length == 0 && selection.location == NSMaxRange(range)) ||
            NSLocationInRange(selection.location, range) || NSIntersectionRange(selection, range).length > 0
    }

    static func toggle(in text: String, selection: NSRange) -> MarkdownFormatter.Result {
        let ns = text as NSString
        if let block = blocks(in: text).first(where: { $0.intersects(selection) }) {
            guard NSMaxRange(selection) <= NSMaxRange(block.range), selection.location >= block.range.location else {
                return .init(text: text, selection: selection)
            }
            return .init(text: ns.replacingCharacters(in: block.range, with: ns.substring(with: block.body)),
                         selection: NSRange(location: block.range.location, length: block.body.length))
        }
        let source = ns.substring(with: selection)
        let wrapped = wrap(source, language: recognize(source) ?? "")
        let before = ns.lineRange(for: selection).location == selection.location ? "" : "\n"
        let after = NSMaxRange(selection) == ns.length || [10, 13].contains(ns.character(at: NSMaxRange(selection))) ? "" : "\n"
        return .init(text: ns.replacingCharacters(in: selection, with: before + wrapped.text + after),
                     selection: NSRange(location: selection.location + before.utf16.count + wrapped.offset, length: selection.length))
    }
}
