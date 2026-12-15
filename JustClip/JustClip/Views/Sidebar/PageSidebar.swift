import JustClipDomain
import JustClipPresentation
import SwiftUI

struct PageSidebar: View {
    @Bindable var viewModel: PageListViewModel

    var body: some View {
        List(selection: $viewModel.selection) {
            ForEach(viewModel.pages) { page in
                PageRow(page: page)
                    .tag(page.id)
            }
            .onDelete { offsets in
                viewModel.delete(ids: offsets.map { viewModel.pages[$0].id })
            }
            .onMove { source, destination in
                viewModel.move(fromOffsets: source, toOffset: destination)
            }

            // The big + always sits right under the last page.
            NewPageButton { viewModel.createPage() }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .selectionDisabled()
        }
        .contextMenu(forSelectionType: Page.ID.self) { ids in
            Button("Delete", systemImage: "trash", role: .destructive) {
                viewModel.delete(ids: ids)
            }
        }
        .navigationTitle("JustClip")
        #if os(macOS)
        .navigationSplitViewColumnWidth(min: 180, ideal: 220)
        #endif
    }
}
