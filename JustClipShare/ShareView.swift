import JustClipDomain
import JustClipPresentation
import SwiftUI

/// The share sheet: edit the clip, pick a page, add.
struct ShareView: View {
    @Bindable var viewModel: ShareViewModel
    let onCancel: () -> Void
    let onAdded: () -> Void

    var body: some View {
        #if os(iOS)
        NavigationStack {
            form
                .navigationTitle("JustClip")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel", action: onCancel)
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Add") { add() }
                            .disabled(!viewModel.canAdd)
                    }
                }
        }
        #else
        // The Mac share window has no toolbar: title on top, buttons at the bottom.
        VStack(spacing: 0) {
            Text("Add to JustClip")
                .font(.headline)
                .padding(.top, 14)
            form
            HStack {
                Spacer()
                Button("Cancel", action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button("Add") { add() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!viewModel.canAdd)
            }
            .padding([.horizontal, .bottom], 16)
        }
        #endif
    }

    private func add() {
        if viewModel.add() { onAdded() }
    }

    private var form: some View {
            Form {
                Section {
                    TextField("Clip", text: $viewModel.text, axis: .vertical)
                        .lineLimit(3...10)
                }

                Section("Add to") {
                    Picker("Page", selection: $viewModel.choice) {
                        ForEach(viewModel.pages) { page in
                            Text(page.title).tag(ShareViewModel.Choice.page(page.id))
                        }
                        Label("New Page", systemImage: "plus").tag(ShareViewModel.Choice.newPage)
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()

                    if viewModel.choice != .newPage {
                        Picker("Position", selection: $viewModel.position) {
                            Text("Top").tag(ClipPosition.top)
                            Text("Bottom").tag(ClipPosition.bottom)
                        }
                        .pickerStyle(.segmented)
                    }
                }

                if let error = viewModel.errorMessage {
                    Text(error).foregroundStyle(.red)
                }
            }
            .formStyle(.grouped)
    }
}

/// Shown if the shared App Group container can't be opened (a signing problem).
struct ShareUnavailableView: View {
    let onClose: () -> Void

    var body: some View {
        VStack {
            ContentUnavailableView(
                "Can't Add to JustClip",
                systemImage: "exclamationmark.triangle",
                description: Text("JustClip's shared storage isn't available. Try reinstalling JustClip.")
            )
            Button("Close", action: onClose)
                .keyboardShortcut(.cancelAction)
                .padding(.bottom, 16)
        }
    }
}

#Preview {
    ShareView(
        viewModel: ShareViewModel(
            text: "[A post](https://example.com)",
            inbox: InMemoryShareInbox(pages: [PageSummary(id: UUID(), title: "Reading list")]),
            lastPageID: nil
        ),
        onCancel: {},
        onAdded: {}
    )
}
