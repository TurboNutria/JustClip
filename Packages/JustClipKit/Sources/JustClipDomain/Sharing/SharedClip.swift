import Foundation

/// A clip shared from another app, waiting to be added to a page.
///
/// The share extension can't open the database (that stays with the app, which runs
/// iCloud sync), so it drops clips in a shared ``ShareInbox`` and the app adds them the
/// next time it's opened or comes to the front.
public struct SharedClip: Identifiable, Codable, Equatable, Sendable {
    public enum Destination: Codable, Equatable, Sendable {
        case page(UUID)
        case newPage
    }

    public let id: UUID
    public let text: String
    /// Pictures shared along with (or instead of) the text, ready to store.
    public let images: [SharedImage]
    public let destination: Destination
    public let position: ClipPosition
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        text: String,
        images: [SharedImage] = [],
        destination: Destination,
        position: ClipPosition = .bottom,
        createdAt: Date = .now
    ) {
        self.id = id
        self.text = text
        self.images = images
        self.destination = destination
        self.position = position
        self.createdAt = createdAt
    }

    /// What goes into the page: the text, then one image line per picture.
    public var markdown: String {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let lines = (text.isEmpty ? [] : [text]) + images.map { ImageReference.markdown(for: $0.id) }
        return lines.joined(separator: "\n")
    }

    private enum CodingKeys: String, CodingKey {
        case id, text, images, destination, position, createdAt
    }

    /// Clips written before images were supported have no `images` key.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        text = try container.decode(String.self, forKey: .text)
        images = try container.decodeIfPresent([SharedImage].self, forKey: .images) ?? []
        destination = try container.decode(Destination.self, forKey: .destination)
        position = try container.decode(ClipPosition.self, forKey: .position)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
    }
}

/// A picture in a ``SharedClip``. The share extension has already resized and encoded it
/// (see `ImageNormalizer`), so the app stores it as is. Its `id` becomes the
/// ``PageImage``'s, so importing the same clip twice never makes two copies.
public struct SharedImage: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    /// PNG or JPEG data.
    public let data: Data
    public let pixelWidth: Int
    public let pixelHeight: Int

    public init(id: UUID = UUID(), data: Data, pixelWidth: Int, pixelHeight: Int) {
        self.id = id
        self.data = data
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
    }
}

/// A page as the share extension sees it: enough to pick a destination.
public struct PageSummary: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let title: String

    public init(id: UUID, title: String) {
        self.id = id
        self.title = title
    }
}

/// The shared drop box between the share extension and the app.
public protocol ShareInbox: Sendable {
    func add(_ clip: SharedClip) throws
    /// Waiting clips, oldest first.
    func pending() throws -> [SharedClip]
    func remove(id: UUID) throws

    /// The app keeps this list current so the extension can offer pages to pick from.
    func savePageDirectory(_ pages: [PageSummary]) throws
    func pageDirectory() throws -> [PageSummary]
}

/// A ``ShareInbox`` in memory, for tests and previews.
public final class InMemoryShareInbox: ShareInbox, @unchecked Sendable {
    private let lock = NSLock()
    private var clips: [SharedClip] = []
    private var pages: [PageSummary] = []

    public init(pages: [PageSummary] = []) {
        self.pages = pages
    }

    public func add(_ clip: SharedClip) throws {
        lock.withLock { clips.append(clip) }
    }

    public func pending() throws -> [SharedClip] {
        lock.withLock { clips.sorted { $0.createdAt < $1.createdAt } }
    }

    public func remove(id: UUID) throws {
        lock.withLock { clips.removeAll { $0.id == id } }
    }

    public func savePageDirectory(_ pages: [PageSummary]) throws {
        lock.withLock { self.pages = pages }
    }

    public func pageDirectory() throws -> [PageSummary] {
        lock.withLock { pages }
    }
}
