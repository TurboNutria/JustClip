import Foundation

/// Derives a page's title and preview from its markdown body.
/// The title is the first non-empty line, with markdown syntax removed.
public enum PageTitle {
    public static let placeholder = String(localized: "New Page", bundle: .module, comment: "Title of a page with no text yet.")

    public static func title(from body: String) -> String {
        guard let first = contentLines(of: body).first else { return placeholder }
        // A page that starts with a bare link reads better as its site: "amzn.eu".
        if LinkText.isBareURL(first), let host = LinkText.host(of: first) { return host }
        return first
    }

    public static func preview(from body: String) -> String {
        let lines = contentLines(of: body)
        return lines.count > 1 ? lines[1] : ""
    }

    /// Non-empty lines with syntax stripped. Drawing lines are skipped because they have no text.
    static func contentLines(of body: String) -> [String] {
        CodeBlock.lines(in: body)
            .lazy
            .filter { $0.literal || !ImageReference.isAttachmentLine($0.text) }
            .map { $0.literal ? $0.text : MarkdownParser.plainText(of: $0.text) }
            .filter { !$0.isEmpty }
            .prefix(2)
            .map { $0 }
    }
}
