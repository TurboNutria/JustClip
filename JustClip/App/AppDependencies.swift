import JustClipData
import JustClipDomain
import JustClipPresentation
import OSLog
import SwiftData
#if os(macOS)
import AppKit
#endif

/// Composition root: the only place that knows which concrete repository the app uses.
@MainActor
final class AppDependencies {
    let repository: any PageRepository
    let pageList: PageListViewModel
    private let container: ModelContainer

    #if os(macOS)
    /// Set once the main window appears (see `JustClipApp`).
    var openMainWindow: () -> Void = {}
    private var menuBar: MenuBarController?
    #endif

    init() {
        container = Self.makeContainer()
        repository = SwiftDataPageRepository(container: container)
        pageList = PageListViewModel(repository: repository)
        cleanUpDrawings()
        #if os(macOS)
        startMenuBarWhenLaunched()
        #endif
    }

    #if os(macOS)
    /// The status item and hotkey need a running NSApplication, which SwiftUI hasn't
    /// finished setting up when this object is created.
    private func startMenuBarWhenLaunched() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.didFinishLaunchingNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.startMenuBar() }
        }
    }

    private func startMenuBar() {
        guard menuBar == nil else { return }
        menuBar = MenuBarController(repository: repository) { [weak self] in
            NSApp.activate()
            if let window = NSApp.windows.first(where: { $0.isVisible && $0.canBecomeMain }) {
                window.makeKeyAndOrderFront(nil)
            } else {
                self?.openMainWindow()
            }
        }
    }
    #endif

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
