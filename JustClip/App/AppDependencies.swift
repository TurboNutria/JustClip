import JustClipData
import JustClipDomain
import JustClipPresentation
import OSLog
import SwiftData

/// Composition root: the only place that knows which concrete repository the app uses.
@MainActor
final class AppDependencies {
    let repository: any PageRepository
    let pageList: PageListViewModel
    private let container: ModelContainer

    init() {
        container = Self.makeContainer()
        repository = SwiftDataPageRepository(container: container)
        pageList = PageListViewModel(repository: repository)
        cleanUpDrawings()
    }

    /// Removes drawings no page refers to any more (see `DrawingCleanup` for the rules).
    /// Runs once per launch, after the first frame.
    private func cleanUpDrawings() {
        let repository = repository
        Task { @MainActor in
            let log = Logger(subsystem: "dev.aurasilos.JustClip", category: "Store")
            do {
                let removed = try DrawingCleanup.run(using: repository)
                if removed > 0 { log.info("Removed \(removed) unused drawing(s)") }
            } catch {
                log.error("Drawing cleanup failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// iCloud first. If the store can't open (e.g. a bad migration during development),
    /// fall back to local-only so the app still launches, and log why.
    private static func makeContainer() -> ModelContainer {
        let log = Logger(subsystem: "dev.aurasilos.JustClip", category: "Store")
        do {
            return try JustClipStore.makeContainer(sync: .iCloud)
        } catch {
            log.error("iCloud store failed to open: \(error.localizedDescription, privacy: .public)")
        }
        do {
            return try JustClipStore.makeContainer(sync: .localOnly)
        } catch {
            fatalError("Could not open any store: \(error)")
        }
    }
}
