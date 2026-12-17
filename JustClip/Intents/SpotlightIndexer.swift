import AppIntents
import CoreSpotlight
import JustClipDomain
import OSLog

/// Keeps every page with text in Spotlight, and up to date as pages change
/// (here or on another device through iCloud). Tapping a result runs ``OpenPageIntent``.
@MainActor
final class SpotlightIndexer {
    private let repository: any PageRepository
    private let index = CSSearchableIndex.default()
    private let log = Logger(subsystem: "dev.aurasilos.JustClip", category: "Spotlight")
    /// What Spotlight has: each page's ID and the edit date it was indexed at.
    private var indexed: [UUID: Date] = [:]
    private var titles: [UUID: String] = [:]
    private var pendingSync: Task<Void, Never>?

    init(repository: any PageRepository) {
        self.repository = repository
    }

    /// Indexes everything once, then follows changes. Typing saves often, so changes
    /// are gathered for a moment before Spotlight is updated.
    func start() {
        Task {
            await rebuild()
            for await _ in repository.changes() {
                pendingSync?.cancel()
                pendingSync = Task {
                    try? await Task.sleep(for: .seconds(2))
                    guard !Task.isCancelled else { return }
                    await sync()
                }
            }
        }
    }

    /// Starts from a clean index, so pages deleted while the app wasn't running go too.
    private func rebuild() async {
        do {
            try await index.deleteAppEntities(ofType: PageEntity.self)
        } catch {
            log.error("Clearing the Spotlight index failed: \(error.localizedDescription, privacy: .public)")
        }
        indexed = [:]
        await sync()
    }

    /// Indexes pages that are new or edited since last time, and removes deleted
    /// (or emptied) ones.
    private func sync() async {
        guard let pages = try? repository.pages().filter({ !$0.isBlank }) else { return }
        let current = Dictionary(pages.map { ($0.id, $0.modifiedAt) }, uniquingKeysWith: { first, _ in first })
        let changed = pages.filter { indexed[$0.id] != $0.modifiedAt }
        let removed = indexed.keys.filter { current[$0] == nil }

        do {
            if !removed.isEmpty {
                try await index.deleteAppEntities(identifiedBy: Array(removed), ofType: PageEntity.self)
            }
            if !changed.isEmpty {
                try await index.indexAppEntities(changed.map(PageEntity.init(page:)))
            }
            indexed = current
        } catch {
            log.error("Updating the Spotlight index failed: \(error.localizedDescription, privacy: .public)")
        }

        // Siri phrases like "Open Groceries in ScratchClip" use the page names.
        let newTitles = Dictionary(pages.map { ($0.id, $0.title) }, uniquingKeysWith: { first, _ in first })
        if newTitles != titles {
            titles = newTitles
            JustClipShortcuts.updateAppShortcutParameters()
        }
    }
}
