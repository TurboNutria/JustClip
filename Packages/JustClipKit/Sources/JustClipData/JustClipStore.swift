import Foundation
import SwiftData

/// Builds the app's SwiftData container.
public enum JustClipStore {
    public enum Sync: Sendable {
        /// Sync through the first iCloud container in the app's entitlements.
        /// Without the iCloud capability this falls back to a local-only store.
        case iCloud
        case localOnly
    }

    static let schema = Schema([PageRecord.self, DrawingRecord.self, ImageRecord.self])

    public static func makeContainer(sync: Sync = .iCloud, inMemory: Bool = false) throws -> ModelContainer {
        let configuration = ModelConfiguration(
            "JustClip",
            schema: schema,
            isStoredInMemoryOnly: inMemory,
            // Keep the database in the app's own container. With the default
            // (`.automatic`), adding the App Group for the share extension would move
            // the store into the group, and existing installs would open a new, empty
            // database. The group only holds the share inbox (see `FileShareInbox`).
            groupContainer: .none,
            cloudKitDatabase: sync == .iCloud ? .automatic : .none
        )
        return try ModelContainer(for: schema, configurations: configuration)
    }
}
