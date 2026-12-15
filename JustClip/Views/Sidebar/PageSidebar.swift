import JustClipDomain
import JustClipPresentation
import SwiftUI

struct PageSidebar: View {
    @Bindable var viewModel: PageListViewModel

    var body: some View {
        List(selection: $viewModel.selection) {
            ForEach(viewModel.pages) { page in
                PageRow(page: page, isSelected: viewModel.selection == page.id) { viewModel.drawing(id: $0) }
                    .tag(page.id)
                    // Selection highlights in the page's own colour, not the app blue.
                    .listItemTint(page.displayColor.color)
            }
            .onDelete { offsets in
                viewModel.delete(ids: offsets.map { viewModel.pages[$0].id })
            }
            .onMove { source, destination in
                viewModel.move(fromOffsets: source, toOffset: destination)
            }

            // The big + always sits right under the last page.
            NewPageButton(tint: viewModel.nextColor.color) { viewModel.createPage() }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .selectionDisabled()
        }
        .contextMenu(forSelectionType: Page.ID.self) { ids in
            if ids.count == 1, let id = ids.first, let page = viewModel.page(id: id) {
                Picker("Colour", systemImage: "paintpalette", selection: Binding(
                    get: { page.displayColor },
                    set: { viewModel.setColor($0, for: id) }
                )) {
                    ForEach(PageColor.allCases, id: \.self) { color in
                        Label(color.name, systemImage: "circle.fill")
                            .tint(color.color)
                            .tag(color)
                    }
                }
                .pickerStyle(.menu)
            }
            Button("Delete", systemImage: "trash", role: .destructive) {
                viewModel.delete(ids: ids)
            }
        }
        .navigationTitle("JustClip")
        #if os(iOS)
        .listRowSpacing(4)
        .navigationSubtitle(pageCount)
        #endif
        #if os(macOS)
        .navigationSplitViewColumnWidth(min: 220, ideal: 260)
        #endif
    }

    private var pageCount: String {
        let count = viewModel.pages.filter { !$0.isBlank }.count
        return count == 1 ? String(localized: "1 page") : String(localized: "\(count) pages")
    }
}
