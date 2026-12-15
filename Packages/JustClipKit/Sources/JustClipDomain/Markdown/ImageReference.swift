import Foundation

/// How an image (a photo, a scan, or a Continuity Sketch from an iPhone or iPad) is
/// referenced from a page: a whole line, `![image](justclip://image/<UUID>)`.
/// The picture itself lives in a ``PageImage``.
public enum ImageReference {
    static let prefix = "![image](justclip://image/"

    public static func markdown(for id: UUID) -> String {
        "\(prefix)\(id.uuidString))"
    }

    /// The image ID if `line` is an image reference, otherwise nil.
    public static func imageID<S: StringProtocol>(in line: S) -> UUID? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix(prefix), trimmed.hasSuffix(")") else { return nil }
        return UUID(uuidString: String(trimmed.dropFirst(prefix.count).dropLast()))
    }

    /// All image IDs referenced in a body, in order of appearance.
    public static func imageIDs(in body: String) -> [UUID] {
        body.split(whereSeparator: \.isNewline).compactMap { imageID(in: $0) }
    }

    /// True for lines that hold an attachment (drawing or image) and no text.
    public static func isAttachmentLine<S: StringProtocol>(_ line: S) -> Bool {
        imageID(in: line) != nil || DrawingReference.drawingID(in: line) != nil
    }
}
