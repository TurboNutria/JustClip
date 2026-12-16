import JustClipDomain
import JustClipPresentation
import SwiftUI

struct PageSidebar: View {
    @Environment(\.notebook) private var notebook
    @State private var showsSettings = false
    @FocusState private var isSearchFocused: Bool
    @Bindable var viewModel: PageListViewModel
    let usesSidebar: Bool
    /// Set by the "Search Pages" command (⌥⌘F) to put the cursor in the search field.
    @Binding var searchRequested: Bool

    var body: some View {
        List(selection: $viewModel.selection) {
            if viewModel.isSearching {
                let terms = PageSearch.terms(in: viewModel.searchQuery)
                ForEach(viewModel.searchResults) { result in
                    row(for: result.page, match: PageRow.Match(terms: terms, snippet: result.snippet))
                }
                // Reordering only makes sense in the full list.
                .onDelete { offsets in
                    viewModel.delete(ids: offsets.map { viewModel.searchResults[$0].id })
                }
            } else {
                ForEach(viewModel.pages) { page in
                    row(for: page, match: nil)
                }
                .onDelete { offsets in
                    viewModel.delete(ids: offsets.map { viewModel.pages[$0].id })
                }
                .onMove { source, destination in
                    viewModel.move(fromOffsets: source, toOffset: destination)
                }
            }
        }
        .overlay {
            if viewModel.isSearching, viewModel.searchResults.isEmpty {
                ContentUnavailableView.search(text: viewModel.searchQuery)
            }
        }
        .searchable(text: $viewModel.searchQuery, placement: .sidebar, prompt: "Search Pages")
        .searchFocused($isSearchFocused)
        .onChange(of: searchRequested) { _, requested in
            guard requested else { return }
            isSearchFocused = true
            searchRequested = false
        }
        .scrollContentBackground(.hidden)
        .background((usesSidebar ? notebook.sidebarBackground : notebook.background).ignoresSafeArea())
        #if os(iOS)
        .sheet(isPresented: $showsSettings) {
            NavigationStack {
                Form { ThemePicker() }
                    .navigationTitle("Settings")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showsSettings = false }
                        }
                    }
            }
            .presentationDetents([.medium, .large])
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Settings", systemImage: "gearshape") { showsSettings = true }
            }
        }
        #endif
        .safeAreaInset(edge: .bottom, spacing: 0) {
            NewPageButton {
                viewModel.createPage()
            }
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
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
        .listStyle(.plain)
        .listRowSpacing(0)
        .navigationSubtitle(pageCount)
        #endif
        #if os(macOS)
        .navigationSplitViewColumnWidth(min: 220, ideal: 260)
        #endif
    }

    private func row(for page: Page, match: PageRow.Match?) -> some View {
        PageRow(page: page, drawing: { viewModel.drawing(id: $0) }, image: { viewModel.image(id: $0) }, match: match)
            .tag(page.id)
            .listRowBackground(Color.clear)
            // Selection highlights in the page's own colour, not the app blue.
            .listItemTint(page.displayColor.color)
    }

    private var pageCount: String {
        let count = viewModel.pages.filter { !$0.isBlank }.count
        return count == 1 ? String(localized: "1 page") : String(localized: "\(count) pages")
    }
}
