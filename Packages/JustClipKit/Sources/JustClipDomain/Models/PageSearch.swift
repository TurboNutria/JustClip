import Foundation

/// Finds pages by their text. Used by the sidebar and the Mac menu bar popover.
///
/// - Every word of the query has to appear somewhere in the page, in any order.
/// - Matching ignores case and accents ("cafe" finds "Café").
/// - It looks at the text as it reads on the page (no markdown), plus link addresses,
///   so "amazon" finds `[Headphones](https://amazon.es/…)`.
/// - Pages whose title holds every word come first; otherwise sidebar order is kept.
public enum PageSearch {
    public struct Result: Identifiable, Equatable, Sendable {
        public let page: Page
        /// The body line that best shows why the page matched; nil when the title has
        /// every word.
        public let snippet: String?

        public var id: Page.ID { page.id }

        public init(page: Page, snippet: String?) {
            self.page = page
            self.snippet = snippet
        }
    }

    static let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]

    /// The query's words. Empty when there's nothing to search for.
    public static func terms(in query: String) -> [String] {
        query.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    /// Matching pages, best first. Blank pages never match. An empty query matches nothing
    /// (the caller shows the full list instead).
    public static func results(for query: String, in pages: [Page]) -> [Result] {
        let terms = terms(in: query)
        guard !terms.isEmpty else { return [] }

        var titleMatches: [Result] = []
        var otherMatches: [Result] = []
        for page in pages where !page.isBlank {
            let lines = searchableLines(of: page.body)
            guard terms.allSatisfy({ term in lines.contains { contains($0, term) } }) else { continue }

            let title = page.title
            let titleHasAll = terms.allSatisfy { contains(title, $0) }
            let result = Result(page: page, snippet: titleHasAll ? nil : snippet(in: lines.dropFirst(), terms: terms))
            if titleHasAll {
                titleMatches.append(result)
            } else {
                otherMatches.append(result)
            }
        }
        return titleMatches + otherMatches
    }

    /// Where each of `terms` appears in `text`, for highlighting. Sorted, may overlap.
    public static func matchRanges(of terms: [String], in text: String) -> [Range<String.Index>] {
        var ranges: [Range<String.Index>] = []
        for term in terms where !term.isEmpty {
            var searchStart = text.startIndex
            while searchStart < text.endIndex,
                  let range = text.range(of: term, options: options, range: searchStart..<text.endIndex) {
                ranges.append(range)
                searchStart = range.upperBound
            }
        }
        return ranges.sorted { $0.lowerBound < $1.lowerBound }
    }

    /// The page's text as it reads, one line per line, plus link addresses: what
    /// Spotlight indexes. Picture and drawing lines are left out.
    public static func searchableText(of body: String) -> String {
        searchableLines(of: body).joined(separator: "\n")
    }

    // MARK: - Helpers

    private static func contains(_ text: String, _ term: String) -> Bool {
        text.range(of: term, options: options) != nil
    }

    /// Each line with text, as it reads on the page, followed by its link addresses.
    /// The first one is the title line.
    static func searchableLines(of body: String) -> [String] {
        CodeBlock.lines(in: body).compactMap { entry -> String? in
            let line = entry.text
            if entry.literal { return line.isEmpty ? nil : line }
            guard !ImageReference.isAttachmentLine(line) else { return nil }
            let plain = MarkdownParser.plainText(of: line)
            let links = MarkdownParser.parse(line).compactMap { token -> String? in
                if case .link(let destination) = token.kind, !plain.contains(destination) { return destination }
                return nil
            }
            let searchable = ([plain] + links).filter { !$0.isEmpty }.joined(separator: " ")
            return searchable.isEmpty ? nil : searchable
        }
    }

    /// The body line with the most query words, trimmed so the first match shows.
    private static func snippet(in lines: ArraySlice<String>, terms: [String]) -> String? {
        var best: (line: String, score: Int)?
        for line in lines {
            let score = terms.filter { contains(line, $0) }.count
            if score > (best?.score ?? 0) { best = (line, score) }
        }
        guard let best else { return nil }
        return trimmed(best.line, around: terms)
    }

    /// Long lines start a little before the first match, so it isn't cut off in the row.
    static func trimmed(_ line: String, around terms: [String], lead: Int = 24) -> String {
        guard let first = matchRanges(of: terms, in: line).first else { return line }
        let offset = line.distance(from: line.startIndex, to: first.lowerBound)
        guard offset > lead + 8 else { return line }
        var start = line.index(first.lowerBound, offsetBy: -lead)
        // Start at a word boundary.
        if let space = line[start..<first.lowerBound].firstIndex(where: \.isWhitespace) {
            start = line.index(after: space)
        }
        return "…" + line[start...]
    }
}
