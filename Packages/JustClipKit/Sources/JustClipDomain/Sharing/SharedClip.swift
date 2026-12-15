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
    public let destination: Destination
    public let position: ClipPosition
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        text: String,
        destination: Destination,
        position: ClipPosition = .bottom,
        createdAt: Date = .now
    ) {
        self.id = id
        self.text = text
        self.destination = destination
        self.position = position
        self.createdAt = createdAt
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
