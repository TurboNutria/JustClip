import JustClipDomain
import JustClipPresentation
import SwiftUI

@main
struct JustClipApp: App {
    @State private var dependencies = AppDependencies()

    var body: some Scene {
        WindowGroup(id: SceneID.main) {
            RootSplitView(pageList: dependencies.pageList, repository: dependencies.repository)
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Page") { dependencies.pageList.createPage() }
                    .keyboardShortcut("n")
            }
        }

        #if os(macOS)
        MenuBarExtra("JustClip", systemImage: "scissors") {
            QuickAddView(repository: dependencies.repository)
        }
        .menuBarExtraStyle(.window)
        #endif
    }
}

enum SceneID {
    static let main = "main"
}
