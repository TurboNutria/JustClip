import Foundation

/// What a page's row in the list shows besides its title.
///
/// Picks the most telling thing about the page: a checklist's progress, a link's site,
/// a drawing, or else a short text snippet.
public struct PageOverview: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case text
        case link(host: String)
        case checklist(done: Int, total: Int)
        case drawing(id: UUID)
        case image(id: UUID)
    }

    public let kind: Kind
    /// Up to two content lines after the title, without markup. May be empty.
    public let snippet: String

    public init(kind: Kind, snippet: String) {
        self.kind = kind
        self.snippet = snippet
    }

    public static func of(_ body: String) -> PageOverview {
        let lines = body.split(whereSeparator: \.isNewline).map(String.init)
        let titleIndex = lines.firstIndex { !MarkdownParser.plainText(of: $0).isEmpty }
        let rest = titleIndex.map { Array(lines[($0 + 1)...]) } ?? []

        let snippet = rest
            .filter { !ImageReference.isAttachmentLine($0) }
            .map(MarkdownParser.plainText(of:))
            .filter { !$0.isEmpty }
            .prefix(2)
            .joined(separator: " ")

        let checklist = MarkdownSpeech.checklistItems(in: body)
        if !checklist.isEmpty {
            return PageOverview(
                kind: .checklist(done: checklist.filter(\.isChecked).count, total: checklist.count),
                snippet: snippet
            )
        }
        if let host = firstLinkHost(in: body) {
            return PageOverview(kind: .link(host: host), snippet: snippet)
        }
        if let drawing = DrawingReference.drawingIDs(in: body).first {
            return PageOverview(kind: .drawing(id: drawing), snippet: snippet)
        }
        if let image = ImageReference.imageIDs(in: body).first {
            return PageOverview(kind: .image(id: image), snippet: snippet)
        }
        return PageOverview(kind: .text, snippet: snippet)
    }

    /// The site of the first link (markdown or bare URL), without "www.".
    static func firstLinkHost(in body: String) -> String? {
        for token in MarkdownParser.parse(body) {
            if case .link(let destination) = token.kind, let host = LinkText.host(of: destination) {
                return host
            }
        }
        return LinkText.firstURL(in: body).flatMap { LinkText.host(of: $0) }
    }
}

/// Small helpers for links in text.
public enum LinkText {
    private static let urlPattern = try! NSRegularExpression(pattern: #"https?://[^\s)\]]+"#)

    /// The first bare http(s) URL in `text`.
    public static func firstURL(in text: String) -> String? {
        let range = NSRange(location: 0, length: (text as NSString).length)
        guard let match = urlPattern.firstMatch(in: text, range: range) else { return nil }
        return (text as NSString).substring(with: match.range)
    }

    /// The URL's host without a leading "www.", or nil if it isn't a web URL.
    public static func host(of address: String) -> String? {
        guard let url = URL(string: address), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https", var host = url.host() else { return nil }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        return host
    }

    /// True when `line` is nothing but a URL.
    public static func isBareURL(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return !trimmed.isEmpty && firstURL(in: trimmed) == trimmed
    }
}
