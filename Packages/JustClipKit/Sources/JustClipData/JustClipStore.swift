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

    static let schema = Schema([PageRecord.self, DrawingRecord.self])

    public static func makeContainer(sync: Sync = .iCloud, inMemory: Bool = false) throws -> ModelContainer {
        let configuration = ModelConfiguration(
            "JustClip",
            schema: schema,
            isStoredInMemoryOnly: inMemory,
            cloudKitDatabase: sync == .iCloud ? .automatic : .none
        )
        return try ModelContainer(for: schema, configurations: configuration)
    }
}
