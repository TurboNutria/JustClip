import Foundation

/// Where a quick-add clip goes in a page.
public enum ClipPosition: String, CaseIterable, Codable, Sendable {
    /// Just below the title line, so the title stays put.
    case top
    case bottom
}

public enum ClipInsertion {
    /// Returns `body` with `clip` added at `position`. Never changes the page's first line.
    public static func inserting(_ clip: String, into body: String, at position: ClipPosition) -> String {
        let clip = clip.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clip.isEmpty else { return body }
        let trimmedBody = body.trimmingCharacters(in: .newlines)
        guard !trimmedBody.allSatisfy(\.isWhitespace) else { return clip }

        switch position {
        case .bottom:
            return trimmedBody + "\n" + clip
        case .top:
            guard let firstBreak = trimmedBody.firstIndex(where: \.isNewline) else {
                return trimmedBody + "\n" + clip
            }
            let title = trimmedBody[..<firstBreak]
            let rest = trimmedBody[trimmedBody.index(after: firstBreak)...]
            return title + "\n" + clip + "\n" + rest
        }
    }
}
