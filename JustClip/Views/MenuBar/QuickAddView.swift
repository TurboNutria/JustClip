#if os(macOS)
import AppKit
import JustClipDomain
import JustClipPresentation
import SwiftUI

/// The menu bar popover: type or paste a clip, pick a page, press Return.
/// Shown by ``MenuBarController`` from the menu bar icon or the global hotkey.
struct QuickAddView: View {
    @State private var viewModel: QuickAddViewModel
    @State private var clipboard: String?
    @FocusState private var isFieldFocused: Bool
    @AppStorage("quickAdd.lastTargetPageID") private var lastTargetPageID = ""
    /// Closes the popover. Called shortly after a clip is added, so the ✓ is seen.
    private let onFinish: () -> Void
    private let onOpenApp: () -> Void

    init(repository: any PageRepository, onFinish: @escaping () -> Void = {}, onOpenApp: @escaping () -> Void = {}) {
        let lastTarget = UserDefaults.standard.string(forKey: "quickAdd.lastTargetPageID").flatMap(UUID.init(uuidString:))
        _viewModel = State(initialValue: QuickAddViewModel(repository: repository, lastTargetPageID: lastTarget))
        self.onFinish = onFinish
        self.onOpenApp = onOpenApp
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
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

            Divider()

            Button("Open JustClip", action: onOpenApp)
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .keyboardShortcut("o")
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
