import Foundation

/// What VoiceOver should read for a page.
///
/// The editor hides markdown syntax visually, but the text underneath still has it, so
/// VoiceOver would read "number sign" or "left bracket, space, right bracket". This
/// turns a page into what's actually on screen, line by line.
public enum MarkdownSpeech {
    /// Words for things that are drawn rather than written. The app passes localized ones.
    public struct Labels: Sendable {
        public let checked: String
        public let unchecked: String
        public let drawing: String
        public let image: String

        public init(checked: String, unchecked: String, drawing: String, image: String = "Image") {
            self.checked = checked
            self.unchecked = unchecked
            self.drawing = drawing
            self.image = image
        }
    }

    /// A checklist item, so assistive tech can offer "Check eggs" / "Uncheck milk".
    public struct ChecklistItem: Equatable, Sendable {
        /// UTF-16 offset anywhere on the item's line, for `MarkdownFormatter.toggleCheckbox`.
        public let location: Int
        public let title: String
        public let isChecked: Bool
    }

    /// The page as it reads on screen: syntax removed, checkboxes as words, drawings named.
    public static func spokenText(of body: String, labels: Labels) -> String {
        lines(of: body)
            .map { spokenLine($0.text, labels: labels) }
            .joined(separator: "\n")
    }

    /// Every checklist item in the page, in order.
    public static func checklistItems(in body: String) -> [ChecklistItem] {
        lines(of: body).compactMap { line in
            guard let token = MarkdownParser.parse(line.text).first,
                  case .checkbox(let isChecked) = token.kind else { return nil }
            return ChecklistItem(
                location: line.range.location,
                title: MarkdownParser.plainText(of: line.text),
                isChecked: isChecked
            )
        }
    }

    // MARK: - Private

    private static func spokenLine(_ line: String, labels: Labels) -> String {
        if DrawingReference.drawingID(in: line) != nil { return labels.drawing }
        if ImageReference.imageID(in: line) != nil { return labels.image }
        let text = MarkdownParser.plainText(of: line)
        if let token = MarkdownParser.parse(line).first, case .checkbox(let isChecked) = token.kind {
            return "\(isChecked ? labels.checked : labels.unchecked), \(text)"
        }
        return text
    }

    private static func lines(of body: String) -> [(text: String, range: NSRange)] {
        let ns = body as NSString
        var result: [(text: String, range: NSRange)] = []
        ns.enumerateSubstrings(in: NSRange(location: 0, length: ns.length), options: .byLines) { line, range, _, _ in
            result.append((line ?? "", range))
        }
        return result
    }
}
