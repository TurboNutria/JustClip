import JustClipDomain
import JustClipPresentation
import SwiftUI

/// The share sheet: edit the clip, pick a page, add.
struct ShareView: View {
    @Bindable var viewModel: ShareViewModel
    let onCancel: () -> Void
    let onAdded: () -> Void

    var body: some View {
        NavigationStack {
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
            .navigationTitle("JustClip")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        if viewModel.add() { onAdded() }
                    }
                    .disabled(!viewModel.canAdd)
                }
            }
        }
    }
}

/// Shown if the shared App Group container can't be opened (a signing problem).
struct ShareUnavailableView: View {
    let onClose: () -> Void

    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "Can't Add to JustClip",
                systemImage: "exclamationmark.triangle",
                description: Text("JustClip's shared storage isn't available. Try reinstalling JustClip.")
            )
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", action: onClose)
                }
            }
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
