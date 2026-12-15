import Foundation

/// How a drawing is referenced from a page's markdown body.
///
/// A drawing takes a whole line: `![drawing](justclip://drawing/<UUID>)`.
/// Other markdown apps read this as an image link, so an exported page still
/// makes sense once the drawings are written out as PNGs next to it.
public enum DrawingReference {
    public static let scheme = "justclip"
    static let prefix = "![drawing](justclip://drawing/"

    public static func markdown(for id: UUID) -> String {
        "\(prefix)\(id.uuidString))"
    }

    /// The drawing ID if `line` is a drawing reference, otherwise nil.
    public static func drawingID<S: StringProtocol>(in line: S) -> UUID? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix(prefix), trimmed.hasSuffix(")") else { return nil }
        let uuid = trimmed.dropFirst(prefix.count).dropLast()
        return UUID(uuidString: String(uuid))
    }

    /// All drawing IDs referenced in a body, in order of appearance.
    public static func drawingIDs(in body: String) -> [UUID] {
        body.split(whereSeparator: \.isNewline).compactMap { drawingID(in: $0) }
    }
}
