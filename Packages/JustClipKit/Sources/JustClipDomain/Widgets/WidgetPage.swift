import Foundation

/// A page as the widgets show it: what fits on the Home Screen, already free of markdown.
///
/// The app writes these to the App Group (see ``WidgetPageStore``) whenever pages
/// change; the widget extension only reads them. Like the share extension, it never
/// opens the database, which stays with the app because it runs iCloud sync.
public struct WidgetPage: Identifiable, Codable, Equatable, Sendable {
    /// One line under the title.
    public struct Line: Codable, Equatable, Sendable {
        public enum Kind: Codable, Equatable, Sendable {
            case text
            case heading
            case bullet
            case checkbox(isChecked: Bool)
            case quote
            /// A drawing or picture, shown as a small label.
            case attachment
        }

        public let kind: Kind
        public let text: String

        public init(kind: Kind, text: String) {
            self.kind = kind
            self.text = text
        }
    }

    public let id: UUID
    public let title: String
    public let lines: [Line]
    public let color: PageColor
    public let modifiedAt: Date
    /// Pinned in the app's sidebar; the widgets list these first.
    public let isPinned: Bool

    public init(id: UUID, title: String, lines: [Line], color: PageColor, modifiedAt: Date, isPinned: Bool = false) {
        self.id = id
        self.title = title
        self.lines = lines
        self.color = color
        self.modifiedAt = modifiedAt
        self.isPinned = isPinned
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, lines, color, modifiedAt, isPinned
    }

    /// Snapshots written before pinning existed have no `isPinned`; read them as unpinned.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        lines = try container.decode([Line].self, forKey: .lines)
        color = try container.decode(PageColor.self, forKey: .color)
        modifiedAt = try container.decode(Date.self, forKey: .modifiedAt)
        isPinned = try container.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
    }

    /// The first line with text, for one-line previews in the page list widgets.
    public var preview: String {
        lines.first { $0.kind != .attachment && !$0.text.isEmpty }?.text ?? ""
    }

    /// The most a widget shows: the large page list's rows need one line, a small
    /// page widget fits about eight.
    public static let maxLines = 12

    public init(page: Page) {
        id = page.id
        title = page.title
        color = page.displayColor
        modifiedAt = page.modifiedAt
        isPinned = page.isPinned
        lines = Self.lines(of: page.body)
    }

    /// The body after the title line, line by line, as it reads on the page.
    static func lines(of body: String) -> [Line] {
        var result: [Line] = []
        var seenTitle = false
        for entry in CodeBlock.lines(in: body) {
            let line = entry.text
            if entry.literal {
                guard !line.isEmpty else { continue }
                if seenTitle { result.append(Line(kind: .text, text: line)) }
                seenTitle = true
            } else if ImageReference.imageID(in: line) != nil {
                if seenTitle { result.append(Line(kind: .attachment, text: "Picture")) }
            } else if DrawingReference.drawingID(in: line) != nil {
                if seenTitle { result.append(Line(kind: .attachment, text: "Drawing")) }
            } else {
                let text = MarkdownParser.plainText(of: line)
                guard !text.isEmpty else { continue }
                // The first line with text is the title, shown on its own.
                guard seenTitle else {
                    seenTitle = true
                    continue
                }
                result.append(Line(kind: kind(of: line), text: text))
            }
            if result.count == maxLines { break }
        }
        return result
    }

    private static func kind(of line: String) -> Line.Kind {
        for token in MarkdownParser.parse(line) {
            switch token.kind {
            case .checkbox(let isChecked): return .checkbox(isChecked: isChecked)
            case .bullet: return .bullet
            case .heading: return .heading
            case .quote: return .quote
            default: continue
            }
        }
        return .text
    }
}

/// What the widgets show, in the order they show it: pinned pages first, in their
/// sidebar order, then the rest, most recently edited first. So a pinned page is the
/// one an unconfigured page widget shows, and pinned pages are never pushed off a list.
public enum WidgetPages {
    public static func snapshot(of pages: [Page]) -> [WidgetPage] {
        let shown = pages.filter { !$0.isBlank }
        let pinned = shown.filter(\.isPinned).sorted { $0.sortKey < $1.sortKey }
        let recent = shown.filter { !$0.isPinned }.sorted { $0.modifiedAt > $1.modifiedAt }
        return (pinned + recent).map(WidgetPage.init(page:))
    }
}

/// Where the app leaves the widgets' pages. The app writes, the widget extension reads.
public protocol WidgetPageStore: Sendable {
    /// Returns true when the stored pages changed (so widgets need reloading).
    @discardableResult
    func save(_ pages: [WidgetPage]) throws -> Bool
    func load() -> [WidgetPage]
}
