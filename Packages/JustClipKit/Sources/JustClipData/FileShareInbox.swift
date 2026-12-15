import Foundation
import JustClipDomain

/// ``ShareInbox`` stored as small JSON files in the App Group container, which both
/// the app and the share extension can read and write.
///
/// One file per clip (`Inbox/<id>.json`), written atomically, so the two processes never
/// edit the same file at the same time. The page list is a single `Pages.json`.
public struct FileShareInbox: ShareInbox {
    /// iOS app groups use the "group." prefix; on the Mac they're prefixed with the
    /// team ID (`$(TeamIdentifierPrefix)` in the entitlements).
    #if os(macOS)
    public static let appGroupID = "9L854LSJNS.dev.aurasilos.JustClip"
    #else
    public static let appGroupID = "group.dev.aurasilos.JustClip"
    #endif

    /// Where clips land; the app watches it on the Mac to import right away.
    public let inboxDirectory: URL
    private let directoryFile: URL

    public init(directory: URL) {
        inboxDirectory = directory.appending(path: "Inbox", directoryHint: .isDirectory)
        directoryFile = directory.appending(path: "Pages.json")
    }

    /// The shared container, or nil when the App Group isn't available
    /// (for example in a build without its entitlements).
    public static func appGroup() -> FileShareInbox? {
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) else {
            return nil
        }
        return FileShareInbox(directory: container.appending(path: "Share", directoryHint: .isDirectory))
    }

    public func add(_ clip: SharedClip) throws {
        try FileManager.default.createDirectory(at: inboxDirectory, withIntermediateDirectories: true)
        try Self.encoder.encode(clip).write(to: file(for: clip.id), options: .atomic)
    }

    public func pending() throws -> [SharedClip] {
        let files = (try? FileManager.default.contentsOfDirectory(at: inboxDirectory, includingPropertiesForKeys: nil)) ?? []
        return files
            .filter { $0.pathExtension == "json" }
            // An unreadable file is skipped rather than blocking the rest.
            .compactMap { try? Self.decoder.decode(SharedClip.self, from: Data(contentsOf: $0)) }
            .sorted { $0.createdAt < $1.createdAt }
    }

    public func remove(id: UUID) throws {
        let url = file(for: id)
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return }
        try FileManager.default.removeItem(at: url)
    }

    public func savePageDirectory(_ pages: [PageSummary]) throws {
        try FileManager.default.createDirectory(at: directoryFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Self.encoder.encode(pages).write(to: directoryFile, options: .atomic)
    }

    public func pageDirectory() throws -> [PageSummary] {
        guard let data = try? Data(contentsOf: directoryFile) else { return [] }
        return try Self.decoder.decode([PageSummary].self, from: data)
    }

    private func file(for id: UUID) -> URL {
        inboxDirectory.appending(path: "\(id.uuidString).json")
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}
