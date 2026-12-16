import JustClipDomain
import JustClipPresentation
import SwiftUI

/// Sidebar of pages + editor. On iPhone the split view collapses into a push stack by itself.
struct RootSplitView: View {
    @AppStorage(NotebookTheme.storageKey) private var theme = NotebookTheme.automatic
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    private var usesSidebar: Bool { horizontalSizeClass == .regular }
    #else
    private let usesSidebar = true
    #endif

    @Bindable var pageList: PageListViewModel
    let repository: any PageRepository
    @Binding var searchRequested: Bool

    var body: some View {
        let palette = theme.palette(for: scheme)
        NavigationSplitView {
            PageSidebar(viewModel: pageList, usesSidebar: usesSidebar, searchRequested: $searchRequested)
        } detail: {
            if let id = pageList.selection, let page = pageList.page(id: id) {
                EditorScreen(page: page, repository: repository, autoFocus: page.isBlank)
                    .id(id)
                    // Keep the paper alive when switching to a new editor.
                    .background {
                        palette.background
                            .overlay {
                                page.displayColor.color
                                    .opacity(scheme == .dark ? 0.10 : 0.06)
                                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.25),
                                               value: page.displayColor)
                            }
                            .ignoresSafeArea()
                    }
            } else {
                ContentUnavailableView("No Page Selected", systemImage: "doc.text")
                    .background(palette.background.ignoresSafeArea())
            }
        }
        .environment(\.notebook, palette)
        .preferredColorScheme(theme.scheme)
        .task {
            pageList.launch()
            await pageList.observeChanges()
        }
    }
}

#Preview {
    let repository = InMemoryPageRepository.preview()
    RootSplitView(pageList: PageListViewModel(repository: repository), repository: repository, searchRequested: .constant(false))
}
