import Foundation

/// Decides which drawing lines in a page need their own copy of a drawing.
///
/// A drawing belongs to one page and is drawn in one place. Pasting its line again
/// (in the same page or another one) would make two lines share it, and editing one
/// would change both. So, like attachments in Notes, a pasted drawing becomes a copy.
public enum DrawingCopies {
    /// One drawing line in a page body. `range` covers the line's text, without its newline.
    public struct Occurrence: Equatable, Sendable {
        public let id: UUID
        public let range: NSRange

        public init(id: UUID, range: NSRange) {
            self.id = id
            self.range = range
        }
    }

    /// Every drawing line in `body`, in order.
    public static func occurrences(in body: String) -> [Occurrence] {
        let ns = body as NSString
        var result: [Occurrence] = []
        ns.enumerateSubstrings(in: NSRange(location: 0, length: ns.length), options: .byLines) { line, range, _, _ in
            guard let line, let id = DrawingReference.drawingID(in: line) else { return }
            result.append(Occurrence(id: id, range: range))
        }
        return result
    }

    /// Drawing lines in page `pageID` that must get their own copy:
    /// - a repeat of a drawing already used earlier in the page, or
    /// - a drawing that belongs to another page.
    ///
    /// `owner` returns a drawing's page, or nil if it isn't stored (missing, or not synced
    /// yet). Those are left alone: there's nothing to copy, and the record may still arrive.
    public static func needingCopy(in body: String, pageID: UUID, owner: (UUID) -> UUID?) -> [Occurrence] {
        var seen = Set<UUID>()
        var result: [Occurrence] = []
        for occurrence in occurrences(in: body) {
            let isRepeat = !seen.insert(occurrence.id).inserted
            guard let ownerID = owner(occurrence.id) else { continue }
            if isRepeat || ownerID != pageID {
                result.append(occurrence)
            }
        }
        return result
    }

    /// `body` with one drawing line pointed at `newID`. A UUID's text is always the same
    /// length, so other ranges and the cursor stay valid.
    public static func replacing(_ occurrence: Occurrence, with newID: UUID, in body: String) -> String {
        let ns = body as NSString
        guard NSMaxRange(occurrence.range) <= ns.length else { return body }
        return ns.replacingCharacters(in: occurrence.range, with: DrawingReference.markdown(for: newID))
    }
}

extension DrawingCopies {
    /// What ``copyBorrowedDrawings(in:pageID:repository:)`` did.
    public struct Adoption: Sendable {
        /// The body, with borrowed drawing lines pointing at their new copies.
        public let body: String
        /// The copies that were saved, in order.
        public let copies: [Drawing]
    }

    /// Gives every borrowed drawing line in `body` its own copy, owned by `pageID`.
    ///
    /// Shared by the editor and Mac quick add, so both follow the same rule.
    /// The page must already be saved: a drawing has to belong to a stored page.
    @MainActor
    public static func copyBorrowedDrawings(
        in body: String,
        pageID: UUID,
        repository: any PageRepository
    ) throws -> Adoption {
        let needing = needingCopy(in: body, pageID: pageID) { id in
            (try? repository.drawing(id: id))?.pageID
        }
        var body = body
        var copies: [Drawing] = []
        for occurrence in needing {
            guard let source = try repository.drawing(id: occurrence.id) else { continue }
            let copy = Drawing(pageID: pageID, strokeData: source.strokeData, height: source.height)
            try repository.save(copy)
            copies.append(copy)
            body = replacing(occurrence, with: copy.id, in: body)
        }
        return Adoption(body: body, copies: copies)
    }
}
