#if os(macOS)
import AppKit
import JustClipDomain
import JustClipPresentation
import SwiftUI

/// The menu bar popover: type or paste a clip, pick a page, press Return.
/// ⌘F switches it to searching the pages, to open one in the app.
/// Shown by ``MenuBarController`` from the menu bar icon or the global hotkey.
struct QuickAddView: View {
    private enum Mode { case clip, search }

    @State private var viewModel: QuickAddViewModel
    @State private var clipboard: String?
    @State private var mode = Mode.clip
    /// The search result Return opens; moved with the arrow keys.
    @State private var highlightedResult = 0
    @FocusState private var isFieldFocused: Bool
    @FocusState private var isSearchFocused: Bool
    @AppStorage("quickAdd.lastTargetPageID") private var lastTargetPageID = ""
    /// Closes the popover. Called shortly after a clip is added, so the ✓ is seen.
    private let onFinish: () -> Void
    private let onOpenApp: () -> Void
    private let onOpenPage: (Page.ID) -> Void

    init(
        repository: any PageRepository,
        onFinish: @escaping () -> Void = {},
        onOpenApp: @escaping () -> Void = {},
        onOpenPage: @escaping (Page.ID) -> Void = { _ in }
    ) {
        let lastTarget = UserDefaults.standard.string(forKey: "quickAdd.lastTargetPageID").flatMap(UUID.init(uuidString:))
        _viewModel = State(initialValue: QuickAddViewModel(repository: repository, lastTargetPageID: lastTarget))
        self.onFinish = onFinish
        self.onOpenApp = onOpenApp
        self.onOpenPage = onOpenPage
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch mode {
            case .clip: clipContent
            case .search: searchContent
            }

            Divider()

            HStack {
                Button("Open ScratchClip", action: onOpenApp)
                    .keyboardShortcut("o")
                Spacer()
                Button(mode == .clip ? "Search Pages" : "Add a Clip") { toggleMode() }
                    .keyboardShortcut("f")
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(width: 340)
        .onAppear {
            viewModel.reload()
            clipboard = NSPasteboard.general.string(forType: .string)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .nilIfEmpty
            isFieldFocused = true
        }
        .onChange(of: viewModel.targetPageID) { _, id in
            lastTargetPageID = id?.uuidString ?? ""
        }
    }

    private func toggleMode() {
        withAnimation(.snappy(duration: 0.2)) {
            mode = mode == .clip ? .search : .clip
        }
        // Focus once the other mode's field is on screen.
        Task { @MainActor in
            if mode == .search { isSearchFocused = true } else { isFieldFocused = true }
        }
    }

    // MARK: Clip

    @ViewBuilder
    private var clipContent: some View {
        TextField("Clip something…", text: $viewModel.text, axis: .vertical)
            .lineLimit(3...8)
            .textFieldStyle(.roundedBorder)
            .focused($isFieldFocused)
            .onSubmit { finish(viewModel.add()) }

        if let clipboard, viewModel.text.isEmpty {
            Button {
                viewModel.text = clipboard
            } label: {
                // Read the clipboard as it would look on the page: "Drawing", not markdown.
                Label("Paste: \(Self.readable(clipboard))", systemImage: "doc.on.clipboard")
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .buttonStyle(.glass)
        }

        HStack {
            Picker("Page", selection: $viewModel.targetPageID) {
                ForEach(viewModel.pages) { page in
                    Text(page.title).tag(Optional(page.id))
                }
            }
            .labelsHidden()

            Picker("Position", selection: $viewModel.position) {
                Text("Top").tag(ClipPosition.top)
                Text("Bottom").tag(ClipPosition.bottom)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
        }

        HStack {
            Button("New Page from Clip") { finish(viewModel.addToNewPage()) }
                .keyboardShortcut("n")
                .disabled(!viewModel.canAdd)
            Spacer()
            Button("Add") { finish(viewModel.add()) }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.glassProminent)
                .disabled(!viewModel.canAdd)
        }

        if let confirmation = viewModel.confirmation {
            Label(confirmation, systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .font(.callout)
        }
        if let error = viewModel.errorMessage {
            Text(error).foregroundStyle(.red).font(.callout)
        }
    }

    // MARK: Search

    @ViewBuilder
    private var searchContent: some View {
        TextField("Search pages", text: $viewModel.searchQuery)
            .textFieldStyle(.roundedBorder)
            .focused($isSearchFocused)
            .onSubmit { openHighlighted() }
            .onKeyPress(.downArrow) { moveHighlight(by: 1) }
            .onKeyPress(.upArrow) { moveHighlight(by: -1) }
            .onChange(of: viewModel.searchQuery) { highlightedResult = 0 }

        let terms = PageSearch.terms(in: viewModel.searchQuery)
        if terms.isEmpty {
            Text("Type to find a page and open it in ScratchClip.")
                .font(.callout)
                .foregroundStyle(.secondary)
        } else if viewModel.searchResults.isEmpty {
            Text("No pages match “\(viewModel.searchQuery)”.")
                .font(.callout)
                .foregroundStyle(.secondary)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(Array(viewModel.searchResults.enumerated()), id: \.element.id) { index, result in
                            SearchResultRow(result: result, terms: terms, isHighlighted: index == highlightedResult) {
                                onOpenPage(result.page.id)
                            }
                            .id(result.id)
                        }
                    }
                }
                .frame(maxHeight: 280)
                .fixedSize(horizontal: false, vertical: true)
                .onChange(of: highlightedResult) { _, index in
                    guard viewModel.searchResults.indices.contains(index) else { return }
                    proxy.scrollTo(viewModel.searchResults[index].id)
                }
            }
        }
    }

    private func moveHighlight(by step: Int) -> KeyPress.Result {
        let count = viewModel.searchResults.count
        guard count > 0 else { return .ignored }
        highlightedResult = min(max(highlightedResult + step, 0), count - 1)
        return .handled
    }

    private func openHighlighted() {
        guard viewModel.searchResults.indices.contains(highlightedResult) else { return }
        onOpenPage(viewModel.searchResults[highlightedResult].page.id)
    }
}

/// One page found by the popover's search: its colour, title and the matching line.
private struct SearchResultRow: View {
    let result: PageSearch.Result
    let terms: [String]
    let isHighlighted: Bool
    let open: () -> Void

    private var tint: Color { result.page.displayColor.color }

    var body: some View {
        Button(action: open) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Circle()
                    .fill(tint)
                    .frame(width: 8, height: 8)
                VStack(alignment: .leading, spacing: 2) {
                    Text(SearchHighlight.attributed(result.page.title, terms: terms, color: tint))
                        .lineLimit(1)
                    if let snippet = result.snippet {
                        Text(SearchHighlight.attributed(snippet, terms: terms, color: tint))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isHighlighted ? tint.opacity(0.15) : .clear, in: .rect(cornerRadius: 6))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the page in ScratchClip")
    }
}

extension QuickAddView {
    /// One line of what `text` shows on a page, without markup.
    static func readable(_ text: String) -> String {
        MarkdownSpeech.spokenText(of: text, labels: .app)
            .split(whereSeparator: \.isNewline)
            .joined(separator: " · ")
    }

    /// After a successful add, leave the ✓ up briefly, then close.
    private func finish(_ added: Bool) {
        guard added else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            onFinish()
        }
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

#Preview {
    QuickAddView(repository: InMemoryPageRepository.preview())
}
#endif
