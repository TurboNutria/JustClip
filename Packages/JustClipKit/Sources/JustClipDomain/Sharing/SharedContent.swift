import Foundation

/// Turns what another app shares into the text of a clip.
public enum SharedContent {
    /// - A link with a title becomes `[title](url)`; without one, the bare URL.
    /// - Shared text is kept, unless it's just the page title or already has the URL in it.
    public static func clipText(text: String?, url: URL?, title: String?) -> String {
        let text = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let title = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard let url else { return text.isEmpty ? title : text }

        let address = url.absoluteString
        let linkTitle = title.isEmpty ? (text.contains(address) ? "" : text) : title
        let link = linkTitle.isEmpty
            ? address
            : "[\(escaped(linkTitle))](\(address))"

        var parts: [String] = []
        if !text.isEmpty, text != title, text != linkTitle {
            parts.append(text)
        }
        if !text.contains(address) {
            parts.append(link)
        }
        return parts.joined(separator: "\n")
    }

    /// Square brackets would end the link label early.
    private static func escaped(_ title: String) -> String {
        title.replacingOccurrences(of: "[", with: "(").replacingOccurrences(of: "]", with: ")")
    }
}
