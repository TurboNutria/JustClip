import JustClipData
import JustClipDomain
import JustClipPresentation
import OSLog
import SwiftData
import WidgetKit
#if os(macOS)
import AppKit
#endif

/// Composition root: the only place that knows which concrete repository the app uses.
@MainActor
final class AppDependencies {
    let repository: any PageRepository
    let pageList: PageListViewModel
    private let container: ModelContainer
    /// Clips from the share extension (iOS). Nil when the App Group isn't available.
    private let shareInbox: (any ShareInbox)?
    private let spotlight: SpotlightIndexer
    /// The pages the widgets show. Nil when the App Group isn't available.
    private let widgetPages = FileWidgetPageStore.appGroup()

    #if os(macOS)
    /// Set once the main window appears (see `JustClipApp`).
    var openMainWindow: () -> Void = {}
    /// Mac preferences (the quick-add shortcut), shown in the Settings window.
    let settings = AppSettings()
    private var menuBar: MenuBarController?
    #endif

    init() {
        #if DEBUG
        if ScreenshotDemo.isEnabled {
            // App Store screenshots: demo pages in memory only. Nothing is saved, synced,
            // indexed or shared with the widgets and the share extension.
            container = try! JustClipStore.makeContainer(sync: .localOnly, inMemory: true)
            let repository = InMemoryPageRepository()
            self.repository = repository
            pageList = PageListViewModel(repository: repository)
            pageList.selection = ScreenshotDemo.seed(repository)
            shareInbox = nil
            spotlight = SpotlightIndexer(repository: repository)
            #if os(macOS)
            ScreenshotDemo.sizeWindowWhenLaunched()
            #endif
            return
        }
        #endif
        container = Self.makeContainer()
        repository = SwiftDataPageRepository(container: container)
        pageList = PageListViewModel(repository: repository)
        let inbox = FileShareInbox.appGroup()
        shareInbox = inbox
        spotlight = SpotlightIndexer(repository: repository)
        spotlight.start()
        cleanUpDrawings()
        keepShareDirectoryCurrent()
        keepWidgetsCurrent()
        #if os(macOS)
        // The Mac app usually keeps running (menu bar), so import as soon as a clip lands
        // instead of waiting to come to the front.
        if let inbox { watchInbox(at: inbox.inboxDirectory) }
        #endif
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
        menuBar = MenuBarController(
            repository: repository,
            settings: settings,
            openMainWindow: { [weak self] in self?.bringMainWindowForward() },
            openPage: { [weak self] id in self?.show(pageID: id) }
        )
    }

    private func bringMainWindowForward() {
        NSApp.activate()
        if let window = NSApp.windows.first(where: { $0.isVisible && $0.canBecomeMain }) {
            window.makeKeyAndOrderFront(nil)
        } else {
            openMainWindow()
        }
    }
    #endif

    /// Shows a page: picked in the menu bar search, in Shortcuts or Siri, or in Spotlight.
    func show(pageID: Page.ID) {
        pageList.reload()
        // A sidebar search that would hide the page ends, so its row is in view.
        if pageList.isSearching, !pageList.searchResults.contains(where: { $0.id == pageID }) {
            pageList.searchQuery = ""
        }
        pageList.selection = pageID
        #if os(macOS)
        bringMainWindowForward()
        #endif
    }

    /// Opens a new, empty page (the "New Page" shortcut).
    func startNewPage() {
        pageList.createPage()
        #if os(macOS)
        bringMainWindowForward()
        #endif
    }

    /// Adds clips shared from other apps to their pages. Runs at launch and whenever the
    /// app comes to the front (see `JustClipApp`).
    func importSharedClips() {
        guard let shareInbox else { return }
        let log = Logger(subsystem: "dev.aurasilos.JustClip", category: "Share")
        do {
            let imported = try SharedClipImport.run(inbox: shareInbox, repository: repository)
            if imported > 0 { log.info("Imported \(imported) shared clip(s)") }
        } catch {
            log.error("Importing shared clips failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    #if os(macOS)
    private var inboxWatcher: DispatchSourceFileSystemObject?

    private func watchInbox(at directory: URL) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let descriptor = open(directory.path(percentEncoded: false), O_EVTONLY)
        guard descriptor >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.importSharedClips() }
        }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        inboxWatcher = source
    }
    #endif

    /// Writes the page list the share extension shows, now and after every change.
    private func keepShareDirectoryCurrent() {
        guard let shareInbox else { return }
        let repository = repository
        Task { @MainActor in
            Self.saveDirectory(of: repository, to: shareInbox)
            for await _ in repository.changes() {
                Self.saveDirectory(of: repository, to: shareInbox)
            }
        }
    }

    /// Writes what the widgets show, now and shortly after every change (typing saves
    /// often), and reloads them when it changed.
    private func keepWidgetsCurrent() {
        guard let widgetPages else { return }
        let repository = repository
        Task { @MainActor in
            Self.saveWidgetPages(of: repository, to: widgetPages)
            var pending: Task<Void, Never>?
            for await _ in repository.changes() {
                pending?.cancel()
                pending = Task { @MainActor in
                    try? await Task.sleep(for: .seconds(1))
                    guard !Task.isCancelled else { return }
                    Self.saveWidgetPages(of: repository, to: widgetPages)
                }
            }
        }
    }

    private static func saveWidgetPages(of repository: any PageRepository, to store: any WidgetPageStore) {
        guard let pages = try? repository.pages() else { return }
        if (try? store.save(WidgetPages.snapshot(of: pages))) == true {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    /// The widgets use the notebook theme picked in Settings.
    func shareThemeWithWidgets(_ theme: NotebookTheme) {
        #if DEBUG
        if ScreenshotDemo.isEnabled { return }
        #endif
        guard let defaults = UserDefaults(suiteName: FileShareInbox.appGroupID),
              defaults.string(forKey: NotebookTheme.sharedKey) != theme.rawValue else { return }
        defaults.set(theme.rawValue, forKey: NotebookTheme.sharedKey)
        WidgetCenter.shared.reloadAllTimelines()
    }

    private static func saveDirectory(of repository: any PageRepository, to inbox: any ShareInbox) {
        guard let pages = try? repository.pages() else { return }
        try? inbox.savePageDirectory(SharedClipImport.directory(of: pages))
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
