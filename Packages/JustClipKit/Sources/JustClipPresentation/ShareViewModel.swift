import Foundation
import JustClipDomain
import Observation

/// Drives the share sheet: edit the clip, pick a page (or a new one), and add it.
/// A clip can be text, pictures, or both.
@Observable
public final class ShareViewModel {
    public enum Choice: Hashable, Sendable {
        case page(UUID)
        case newPage
    }

    public var text: String
    /// Shared pictures, already resized. The person can take any of them out.
    public var images: [SharedImage] = []
    /// True while shared pictures are still being read and resized.
    public var isLoadingImages = false
    public var choice: Choice
    public var position: ClipPosition = .bottom
    public let pages: [PageSummary]
    public private(set) var errorMessage: String?

    private let inbox: any ShareInbox

    /// `lastPageID` is the page used last time, if it still exists.
    public init(text: String, inbox: any ShareInbox, lastPageID: UUID?) {
        self.text = text
        self.inbox = inbox
        let pages = (try? inbox.pageDirectory()) ?? []
        self.pages = pages
        if let lastPageID, pages.contains(where: { $0.id == lastPageID }) {
            choice = .page(lastPageID)
        } else if let last = pages.last {
            choice = .page(last.id)
        } else {
            choice = .newPage
        }
    }

    public var canAdd: Bool {
        !isLoadingImages && (!text.allSatisfy(\.isWhitespace) || !images.isEmpty)
    }

    public func removeImage(id: UUID) {
        images.removeAll { $0.id == id }
    }

    /// The page to remember for next time, if any.
    public var chosenPageID: UUID? {
        if case .page(let id) = choice { return id }
        return nil
    }

    /// Drops the clip in the inbox. Returns true on success, so the sheet can close.
    @discardableResult
    public func add(now: Date = .now) -> Bool {
        guard canAdd else { return false }
        let destination: SharedClip.Destination = switch choice {
        case .page(let id): .page(id)
        case .newPage: .newPage
        }
        do {
            try inbox.add(SharedClip(text: text, images: images, destination: destination, position: position, createdAt: now))
            errorMessage = nil
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}
