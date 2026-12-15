import JustClipDomain
import JustClipPresentation
import SwiftUI

/// Sidebar of pages + editor. On iPhone the split view collapses into a push stack by itself.
struct RootSplitView: View {
    @Bindable var pageList: PageListViewModel
    let repository: any PageRepository

    var body: some View {
        NavigationSplitView {
            PageSidebar(viewModel: pageList)
        } detail: {
            if let id = pageList.selection, let page = pageList.page(id: id) {
                EditorScreen(page: page, repository: repository, autoFocus: page.isBlank)
                    .id(id)
            } else {
                ContentUnavailableView("No Page Selected", systemImage: "doc.text")
            }
        }
        .task {
            pageList.launch()
            await pageList.observeChanges()
        }
    }
}

#Preview {
    let repository = InMemoryPageRepository.preview()
    RootSplitView(pageList: PageListViewModel(repository: repository), repository: repository)
}
