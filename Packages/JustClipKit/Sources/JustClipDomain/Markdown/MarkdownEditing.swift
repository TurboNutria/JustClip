import Foundation

/// Editing rules for a markdown editor whose syntax is hidden.
///
/// The text view stays plain markdown underneath, so these rules stop the cursor and
/// the delete key from landing inside markup the user can't see. All ranges are UTF-16.
public enum MarkdownEditing {
    /// A text change the editor should make instead of the one the keyboard asked for.
    public struct Edit: Equatable, Sendable {
        public let range: NSRange
        public let replacement: String
        /// Where the cursor goes afterwards.
        public let selection: NSRange

        public init(range: NSRange, replacement: String, selection: NSRange) {
            self.range = range
            self.replacement = replacement
            self.selection = selection
        }
    }

    // MARK: - Cursor

    /// Moves a cursor that landed inside hidden syntax to the nearest visible spot.
    ///
    /// `previous` is where the cursor was before, so arrow keys keep their direction
    /// instead of bouncing back. Selections longer than zero are left alone.
    public static func snappedSelection(_ selection: NSRange, previous: NSRange, in text: String) -> NSRange {
        guard selection.length == 0 else { return selection }
        let length = (text as NSString).length
        let p = selection.location
        guard p <= length else { return selection }
        let movingBack = p < previous.location
        let movingForward = p > previous.location

        for run in hiddenRuns(in: text, touching: NSRange(location: p, length: 0)) {
            let a = run.range.lowerBound
            let b = run.range.upperBound
            switch run.kind {
            case .blockPrefix:
                // `# `, `- `, `- [ ] `, `> `: the cursor belongs after the marker,
                // except when arrowing left out of the line.
                guard a <= p, p < b else { continue }
                if movingBack, previous.location >= b, a > 0 { return caret(a - 1) }
                return caret(b)
            case .wholeLine:
                // A drawing line has no visible text, so the cursor jumps over it.
                guard a <= p, p <= b else { continue }
                if movingBack, a > 0 { return caret(a - 1) }
                return caret(b < length ? b + 1 : b)
            case .inline:
                guard a < p, p < b else { continue }
                if movingBack { return caret(a) }
                if movingForward { return caret(b) }
                return caret(p - a <= b - p ? a : b)
            }
        }
        return selection
    }

    // MARK: - Delete

    /// Widens or redirects a one-character deletion that would hit hidden syntax.
    ///
    /// - Inside a block marker: deletes the whole marker (a heading becomes a paragraph).
    /// - Next to a drawing line: deletes the drawing's line, like deleting an attachment.
    /// - Inside inline markers: deletes the visible character on the other side instead,
    ///   so backspacing at the end of **bold** removes a letter, not an invisible `*`.
    ///
    /// A zero-length result means "do nothing".
    public static func expandedDeletion(_ range: NSRange, in text: String, isBackward: Bool) -> NSRange {
        guard range.length == 1 else { return range }
        let ns = text as NSString
        let i = range.location
        guard i < ns.length else { return range }
        let probe = NSRange(location: i, length: min(2, ns.length - i))

        for run in hiddenRuns(in: text, touching: probe) {
            let a = run.range.lowerBound
            let b = run.range.upperBound
            switch run.kind {
            case .blockPrefix:
                if a <= i, i < b { return NSRange(location: a, length: b - a) }
            case .wholeLine:
                if i == b || (a <= i && i < b) {
                    return NSRange(location: a, length: min(b - a + 1, ns.length - a))
                }
                if i == a - 1 { return NSRange(location: a - 1, length: b - a + 1) }
            case .inline:
                guard a <= i, i < b else { continue }
                if isBackward {
                    return a > 0 ? ns.rangeOfComposedCharacterSequence(at: a - 1) : NSRange(location: a, length: 0)
                }
                return b < ns.length ? ns.rangeOfComposedCharacterSequence(at: b) : NSRange(location: b, length: 0)
            }
        }
        return range
    }

    // MARK: - Return

    /// What pressing Return should do on a list or quote line.
    ///
    /// Continues the list with the same marker (checkboxes start unchecked). On an empty
    /// item it removes the marker instead, which ends the list. Nil means "insert a plain newline".
    public static func newlineEdit(replacing selection: NSRange, in text: String) -> Edit? {
        guard selection.length == 0 else { return nil }
        let ns = text as NSString
        guard selection.location <= ns.length else { return nil }
        let line = ns.paragraphRange(for: selection)

        let block = MarkdownParser.parse(text, in: selection).first { token in
            guard token.kind.continuesOnNewline, let marker = token.syntax.first else { return false }
            return marker.lowerBound == line.location
        }
        guard let block, let marker = block.syntax.first, selection.location >= marker.upperBound else { return nil }

        let content = ns.substring(with: NSRange(block.content))
        if content.allSatisfy(\.isWhitespace) {
            return Edit(
                range: NSRange(marker),
                replacement: "",
                selection: NSRange(location: marker.lowerBound, length: 0)
            )
        }

        var prefix = ns.substring(with: NSRange(marker))
        if case .checkbox = block.kind {
            prefix = prefix.replacingOccurrences(of: "[x]", with: "[ ]").replacingOccurrences(of: "[X]", with: "[ ]")
        }
        let insertion = "\n" + prefix
        return Edit(
            range: selection,
            replacement: insertion,
            selection: NSRange(location: selection.location + insertion.utf16.count, length: 0)
        )
    }

    // MARK: - Hidden runs

    enum RunKind { case blockPrefix, inline, wholeLine }

    struct Run {
        let range: Range<Int>
        let kind: RunKind
    }

    static func hiddenRuns(in text: String, touching range: NSRange) -> [Run] {
        MarkdownParser.parse(text, in: range).flatMap { token -> [Run] in
            switch token.kind {
            case .drawing, .image:
                [Run(range: token.content, kind: .wholeLine)]
            case .heading, .bullet, .checkbox, .quote:
                token.syntax.map { Run(range: $0, kind: .blockPrefix) }
            case .bold, .italic, .code, .codeBlock, .link:
                token.syntax.map { Run(range: $0, kind: .inline) }
            }
        }
    }

    private static func caret(_ location: Int) -> NSRange {
        NSRange(location: location, length: 0)
    }
}

extension MarkdownToken.Kind {
    var continuesOnNewline: Bool {
        switch self {
        case .bullet, .checkbox, .quote: true
        default: false
        }
    }
}

/// The smallest replacement that turns one string into another.
///
/// When the ViewModel changes the text (toolbar commands, iCloud updates), the editor
/// applies only this replacement, so the scroll position and cursor don't jump.
public enum TextDiff {
    public static func minimalEdit(from old: String, to new: String) -> (range: NSRange, replacement: String)? {
        let a = Array(old.utf16)
        let b = Array(new.utf16)
        guard a != b else { return nil }

        var prefix = 0
        while prefix < a.count, prefix < b.count, a[prefix] == b[prefix] { prefix += 1 }
        var suffix = 0
        while suffix < a.count - prefix, suffix < b.count - prefix,
              a[a.count - 1 - suffix] == b[b.count - 1 - suffix] { suffix += 1 }

        // Never split a surrogate pair (emoji and other astral characters).
        if prefix > 0, UTF16.isLeadSurrogate(a[prefix - 1]) { prefix -= 1 }
        if suffix > 0, UTF16.isTrailSurrogate(a[a.count - suffix]) { suffix -= 1 }

        let range = NSRange(location: prefix, length: a.count - prefix - suffix)
        let replacement = (new as NSString).substring(with: NSRange(location: prefix, length: b.count - prefix - suffix))
        return (range, replacement)
    }
}
