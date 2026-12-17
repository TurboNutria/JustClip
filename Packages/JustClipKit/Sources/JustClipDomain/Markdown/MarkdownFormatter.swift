import Foundation

/// Toolbar and keyboard-accessory commands. They edit the markdown source.
public enum FormatCommand: Equatable, Sendable {
    case codeBlock
    case heading
    case bold
    case italic
    case checkbox
    case bullet
    case link(label: String, destination: String)

    public static func webLink(label: String, address: String) -> FormatCommand? {
        let address = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let label = label.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !label.contains("]"), !label.contains(where: \.isNewline),
              !address.isEmpty, !address.contains(where: \.isWhitespace) else { return nil }
        let candidate = address.contains("://") ? address : "https://" + address
        guard let url = URL(string: candidate), let host = LinkText.host(of: url.absoluteString),
              !host.isEmpty, url.user == nil, url.password == nil else { return nil }
        let destination = url.absoluteString.replacingOccurrences(of: ")", with: "%29")
        return .link(label: label.isEmpty ? address : label, destination: destination)
    }
}

/// Applies a ``FormatCommand`` to the text around a selection.
///
/// Ranges are UTF-16 (`NSRange`) so the result can go straight back into a text view.
public enum MarkdownFormatter {
    public struct Result: Equatable, Sendable {
        public let text: String
        public let selection: NSRange
    }

    public static func apply(_ command: FormatCommand, to text: String, selection: NSRange) -> Result {
        switch command {
        case .link(let label, let destination):
            let markup = "[\(label)](\(destination))"
            return Result(
                text: (text as NSString).replacingCharacters(in: selection, with: markup),
                selection: NSRange(location: selection.location + markup.utf16.count, length: 0)
            )
        case .codeBlock: return CodeBlock.toggle(in: text, selection: selection)
        case .heading: return toggleLinePrefix("# ", in: text, selection: selection, replacing: ["# ", "## ", "### "])
        case .checkbox: return toggleLinePrefix("- [ ] ", in: text, selection: selection, replacing: ["- [ ] ", "- [x] ", "- "])
        case .bullet: return toggleLinePrefix("- ", in: text, selection: selection, replacing: ["- [ ] ", "- [x] ", "- "])
        case .bold: return wrap(with: "**", in: text, selection: selection)
        case .italic: return wrap(with: "*", in: text, selection: selection)
        }
    }

    /// Flips `- [ ]` ↔ `- [x]` on the line containing `location`.
    public static func toggleCheckbox(in text: String, at location: Int) -> String {
        let ns = text as NSString
        let line = ns.lineRange(for: NSRange(location: location, length: 0))
        let lineText = ns.substring(with: line)
        let leading = lineText.prefix { $0 == " " || $0 == "\t" }.utf16.count
        let marker = NSRange(location: line.location + leading, length: 6)
        guard NSMaxRange(marker) <= ns.length else { return text }
        switch ns.substring(with: marker) {
        case "- [ ] ": return ns.replacingCharacters(in: marker, with: "- [x] ")
        case "- [x] ", "- [X] ": return ns.replacingCharacters(in: marker, with: "- [ ] ")
        default: return text
        }
    }

    // MARK: - Private

    private static func toggleLinePrefix(_ prefix: String, in text: String, selection: NSRange, replacing variants: [String]) -> Result {
        let ns = text as NSString
        let line = ns.lineRange(for: NSRange(location: selection.location, length: 0))
        let lineText = ns.substring(with: line)

        if let existing = variants.first(where: lineText.hasPrefix) {
            let length = existing.utf16.count
            let replacement = existing == prefix ? "" : prefix
            let updated = ns.replacingCharacters(in: NSRange(location: line.location, length: length), with: replacement)
            let delta = replacement.utf16.count - length
            let location = max(line.location, selection.location + delta)
            return Result(text: updated, selection: NSRange(location: location, length: selection.length))
        }

        let updated = ns.replacingCharacters(in: NSRange(location: line.location, length: 0), with: prefix)
        return Result(text: updated, selection: NSRange(location: selection.location + prefix.utf16.count, length: selection.length))
    }

    private static func wrap(with marker: String, in text: String, selection: NSRange) -> Result {
        let ns = text as NSString
        let length = marker.utf16.count
        let before = NSRange(location: selection.location - length, length: length)
        let after = NSRange(location: NSMaxRange(selection), length: length)

        // Already wrapped: unwrap.
        if before.location >= 0, NSMaxRange(after) <= ns.length,
           ns.substring(with: before) == marker, ns.substring(with: after) == marker {
            let withoutAfter = ns.replacingCharacters(in: after, with: "") as NSString
            let updated = withoutAfter.replacingCharacters(in: before, with: "")
            return Result(text: updated, selection: NSRange(location: before.location, length: selection.length))
        }

        let selected = ns.substring(with: selection)
        let updated = ns.replacingCharacters(in: selection, with: marker + selected + marker)
        return Result(text: updated, selection: NSRange(location: selection.location + length, length: selection.length))
    }
}
