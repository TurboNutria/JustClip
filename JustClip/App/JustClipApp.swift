import AppIntents
import JustClipDomain
import JustClipPresentation
import SwiftUI

@main
struct JustClipApp: App {
    @State private var dependencies: AppDependencies
    @State private var searchRequested = false
    #if os(macOS)
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var appDelegate
    #endif
    @AppStorage(NotebookTheme.storageKey) private var theme = NotebookTheme.automatic
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let dependencies = AppDependencies()
        _dependencies = State(initialValue: dependencies)
        // Shortcuts, Siri and Spotlight can launch the app straight into an action,
        // before any view appears, so this has to happen here.
        AppDependencyManager.shared.add(dependency: dependencies)
    }

    var body: some Scene {
        WindowGroup(id: SceneID.main) {
            RootSplitView(pageList: dependencies.pageList, repository: dependencies.repository, searchRequested: $searchRequested)
                #if os(macOS)
                .background(OpenWindowCapture { dependencies.openMainWindow = $0 })
                // ⌘F outside the editor searches the pages (see MacAppDelegate).
                .onAppear { appDelegate.searchPages = { searchRequested = true } }
                #endif
                // Taps on widgets.
                .onOpenURL { url in
                    switch AppLink(url: url) {
                    case .page(let id): dependencies.show(pageID: id)
                    case .newPage: dependencies.startNewPage()
                    case nil: break
                    }
                }
        }
        .onChange(of: theme, initial: true) { _, theme in
            dependencies.shareThemeWithWidgets(theme)
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            // Clips shared from other apps wait in the App Group until the app is in front.
            if phase == .active { dependencies.importSharedClips() }
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Page") { dependencies.pageList.createPage() }
                    .keyboardShortcut("n")
            }
            CommandGroup(after: .textEditing) {
                // Like Notes: ⌘F is for finding within the page, ⌥⌘F searches all pages.
                Button("Search Pages") { searchRequested = true }
                    .keyboardShortcut("f", modifiers: [.command, .option])
            }
        }

        #if os(macOS)
        Settings {
            MacSettingsView(settings: dependencies.settings)
        }
        #endif
    }
}

#if os(macOS)
/// Hands SwiftUI's `openWindow` to AppKit code (the menu bar), which has no environment.
/// The action keeps working after the window that provided it is closed.
private struct OpenWindowCapture: View {
    let capture: (@escaping () -> Void) -> Void
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Color.clear.onAppear {
            let openWindow = openWindow
            capture { openWindow(id: SceneID.main) }
        }
    }
}
#endif

enum SceneID {
    static let main = "main"
}
