import Foundation
import JustClipDomain
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Decodes page images for the editor and keeps them cached.
@MainActor
final class PageImageProvider {
    private var cache: [UUID: (stamp: Date, image: PlatformImage)] = [:]
    private let load: (UUID) -> PageImage?

    init(load: @escaping (UUID) -> PageImage?) {
        self.load = load
    }

    /// The stored image record (for its size) and the decoded picture, if it has arrived.
    func image(for id: UUID) -> (record: PageImage, picture: PlatformImage?)? {
        guard let record = load(id) else { return nil }
        if let cached = cache[id], cached.stamp == record.modifiedAt {
            return (record, cached.image)
        }
        guard let picture = PlatformImage(data: record.data) else { return (record, nil) }
        cache[id] = (record.modifiedAt, picture)
        return (record, picture)
    }
}
