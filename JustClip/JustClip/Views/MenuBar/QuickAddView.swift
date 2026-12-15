#if os(macOS)
import AppKit
import JustClipDomain
import JustClipPresentation
import SwiftUI

/// The menu bar popover: type or paste a clip, pick a page, press Return.
///
/// Not yet wired: the global ⌃⌥Space hotkey (planned with the `KeyboardShortcuts`
/// package) and closing the popover automatically after adding.
struct QuickAddView: View {
    @State private var viewModel: QuickAddViewModel
    @State private var clipboard: String?
    @FocusState private var isFieldFocused: Bool
    @AppStorage("quickAdd.lastTargetPageID") private var lastTargetPageID = ""
    @Environment(\.openWindow) private var openWindow

    init(repository: any PageRepository) {
        let lastTarget = UserDefaults.standard.string(forKey: "quickAdd.lastTargetPageID").flatMap(UUID.init(uuidString:))
        _viewModel = State(initialValue: QuickAddViewModel(repository: repository, lastTargetPageID: lastTarget))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Clip something…", text: $viewModel.text, axis: .vertical)
                .lineLimit(3...8)
                .textFieldStyle(.roundedBorder)
                .focused($isFieldFocused)
                .onSubmit(viewModel.add)

            if let clipboard, viewModel.text.isEmpty {
                Button {
                    viewModel.text = clipboard
                } label: {
                    Label("Paste: \(clipboard)", systemImage: "doc.on.clipboard")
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
                Button("New Page from Clip", action: viewModel.addToNewPage)
                    .keyboardShortcut("n")
                    .disabled(!viewModel.canAdd)
                Spacer()
                Button("Add", action: viewModel.add)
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

            Button("Open JustClip") {
                openWindow(id: SceneID.main)
                NSApp.activate()
            }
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

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

#Preview {
    QuickAddView(repository: InMemoryPageRepository.preview())
}
#endif
