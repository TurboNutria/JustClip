import JustClipDomain
import JustClipPresentation
import SwiftUI

@main
struct JustClipApp: App {
    @State private var dependencies = AppDependencies()

    var body: some Scene {
        WindowGroup(id: SceneID.main) {
            RootSplitView(pageList: dependencies.pageList, repository: dependencies.repository)
                #if os(macOS)
                .background(OpenWindowCapture { dependencies.openMainWindow = $0 })
                #endif
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Page") { dependencies.pageList.createPage() }
                    .keyboardShortcut("n")
            }
        }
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
