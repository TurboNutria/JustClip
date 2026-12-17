import ImageIO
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
                .navigationTitle("ScratchClip")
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
            Text("Add to ScratchClip")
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

    private var hasImages: Bool {
        viewModel.isLoadingImages || !viewModel.images.isEmpty
    }

    /// The shared pictures, each with a button to leave it out.
    private var imageStrip: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                if viewModel.isLoadingImages {
                    ProgressView()
                        .frame(width: 84, height: 84)
                        .accessibilityLabel("Loading pictures")
                }
                ForEach(Array(viewModel.images.enumerated()), id: \.element.id) { index, image in
                    SharedImageThumbnail(data: image.data)
                        .frame(width: 84, height: 84)
                        .clipShape(.rect(cornerRadius: 10))
                        .overlay(alignment: .topTrailing) {
                            Button {
                                withAnimation { viewModel.removeImage(id: image.id) }
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .symbolRenderingMode(.palette)
                                    .foregroundStyle(.white, .black.opacity(0.6))
                                    .font(.title3)
                            }
                            .buttonStyle(.plain)
                            .padding(4)
                            .accessibilityLabel("Remove picture \(index + 1)")
                        }
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel("Picture \(index + 1)")
                }
            }
            .padding(.vertical, 4)
        }
        .scrollIndicators(.hidden)
    }

    private var form: some View {
            Form {
                Section {
                    TextField(hasImages ? "Note" : "Clip", text: $viewModel.text, axis: .vertical)
                        .lineLimit(hasImages ? 1...6 : 3...10)
                }

                if hasImages {
                    Section {
                        imageStrip
                    }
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

/// A small preview of a shared picture, decoded at thumbnail size so ten photos
/// don't use up the share extension's memory.
private struct SharedImageThumbnail: View {
    let data: Data
    @State private var image: CGImage?

    var body: some View {
        ZStack {
            Rectangle().fill(.quaternary)
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFill()
            }
        }
        .task(id: data) {
            let data = data
            image = await Task.detached { Self.thumbnail(of: data) }.value
        }
    }

    nonisolated private static func thumbnail(of data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 256,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

/// Shown if the shared App Group container can't be opened (a signing problem).
struct ShareUnavailableView: View {
    let onClose: () -> Void

    var body: some View {
        VStack {
            ContentUnavailableView(
                "Can't Add to ScratchClip",
                systemImage: "exclamationmark.triangle",
                description: Text("ScratchClip's shared storage isn't available. Try reinstalling ScratchClip.")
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
