import Foundation
import JustClipDomain

/// ``WidgetPageStore`` as one JSON file in the App Group container
/// (`Widgets/Pages.json`), written atomically so the widget never reads half a file.
public struct FileWidgetPageStore: WidgetPageStore {
    private let file: URL

    public init(directory: URL) {
        file = directory.appending(path: "Pages.json")
    }

    /// The shared container, or nil when the App Group isn't available.
    public static func appGroup() -> FileWidgetPageStore? {
        guard let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: FileShareInbox.appGroupID
        ) else { return nil }
        return FileWidgetPageStore(directory: container.appending(path: "Widgets", directoryHint: .isDirectory))
    }

    @discardableResult
    public func save(_ pages: [WidgetPage]) throws -> Bool {
        let data = try Self.encoder.encode(pages)
        if let existing = try? Data(contentsOf: file), existing == data { return false }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file, options: .atomic)
        return true
    }

    public func load() -> [WidgetPage] {
        guard let data = try? Data(contentsOf: file) else { return [] }
        return (try? Self.decoder.decode([WidgetPage].self, from: data)) ?? []
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        // Stable output, so an unchanged snapshot compares equal and widgets aren't
        // reloaded for nothing.
        encoder.outputFormatting = .sortedKeys
        return encoder
    }()

    private static let decoder = JSONDecoder()
}
