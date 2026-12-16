import JustClipDomain
import JustClipPresentation
import SwiftUI
import UniformTypeIdentifiers

struct EditorScreen: View {
    @State private var viewModel: EditorViewModel
    @State private var editingDrawing: Drawing?
    @State private var addingLink = false
    @State private var linkLabel = ""
    @State private var linkAddress = ""
    @State private var linkSelection = NSRange()
    @State private var linkSource = ""
    private let repository: any PageRepository
    private let autoFocus: Bool

    @Environment(\.scenePhase) private var scenePhase
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    init(page: Page, repository: any PageRepository, autoFocus: Bool) {
        _viewModel = State(initialValue: EditorViewModel(page: page, repository: repository))
        self.repository = repository
        self.autoFocus = autoFocus
    }

    var body: some View {
        MarkdownTextView(viewModel: viewModel, autoFocus: autoFocus, editsDrawingsInline: editsDrawingsInline) { id in
            #if os(iOS)
            editingDrawing = viewModel.editableDrawing(id: id)
            #endif
        }
            .ignoresSafeArea(.container, edges: .bottom)
            #if os(macOS)
            .navigationTitle(viewModel.page.isBlank ? "" : viewModel.title)
            #else
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { toolbar }
            .sheet(isPresented: $addingLink, onDismiss: { linkSource = "" }) {
                linkForm
            }
            .tint(viewModel.page.displayColor.color)
            .onDisappear { viewModel.flush() }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { viewModel.flush() }
            }
            .task {
                // Edits from other devices arrive through iCloud.
                for await _ in repository.changes() {
                    viewModel.refreshFromStore()
                }
            }
            #if os(iOS)
            .sheet(item: $editingDrawing) { drawing in
                DrawingSheet(drawing: drawing) { viewModel.save($0) }
            }
            #endif
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            #if os(iOS)
            if horizontalSizeClass == .compact {
                Menu("Format", systemImage: "textformat") { formatButtons }
            } else {
                formatButtons
            }
            #else
            formatButtons
            #endif
        }
        ToolbarItem(placement: .primaryAction) {
            Menu {
                share(.plain, label: "Plain Text (.txt)")
                share(.markdown, label: "Markdown (.md)")
                share(.html, label: "HTML (.html)")
            } label: {
                Label("Share", systemImage: "square.and.arrow.up")
            }
        }
        #if os(iOS)
        if horizontalSizeClass == .compact {
            // iPhone: formatting bar above the keyboard.
            ToolbarItemGroup(placement: .keyboard) {
                formatButtons
                Spacer()
            }
        }
        #endif
    }

    private func share(_ format: PageExport, label: LocalizedStringKey) -> some View {
        let file = SharedPage(
            format: format,
            title: viewModel.title,
            text: viewModel.text,
            drawingPNG: { [repository, pageID = viewModel.page.id] id in
                guard let drawing = try? repository.drawing(id: id), drawing.pageID == pageID else { return nil }
                return DrawingImageProvider.exportPNG(drawing)
            },
            pageImage: { [repository] id in try? repository.image(id: id) }
        )
        return ShareLink(item: file, preview: SharePreview(Text(verbatim: file.filename))) {
            Text(label)
        }
    }

    /// iPad edits drawings in place; iPhone (no Pencil, small screen) uses a full-screen sheet.
    private var editsDrawingsInline: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .pad
        #else
        false
        #endif
    }

    private enum LinkField { case address, label }
    @FocusState private var focusedLinkField: LinkField?

    private var linkForm: some View {
        Group {
            #if os(macOS)
            VStack(alignment: .leading, spacing: 18) {
                Label("Add Link", systemImage: "link")
                    .font(.title2.bold())
                    .labelStyle(.titleAndIcon)
                linkFields
                linkFeedback
                HStack {
                    Spacer()
                    cancelLink
                    addLink
                }
            }
            .textFieldStyle(.roundedBorder)
            .padding(24)
            .frame(width: 420)
            #else
            NavigationStack {
                Form {
                    Section {
                        linkFields
                    } footer: {
                        linkFeedback
                    }
                }
                .navigationTitle("Add Link")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { cancelLink }
                    ToolbarItem(placement: .confirmationAction) { addLink }
                }
            }
            .presentationDetents([.medium, .large])
            #endif
        }
        .tint(viewModel.page.displayColor.color)
        .onAppear { focusedLinkField = linkAddress.isEmpty ? .address : .label }
    }

    @ViewBuilder
    private var linkFields: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Web address", systemImage: "link")
                .font(.subheadline.bold())
            TextField("Web address", text: $linkAddress, prompt: Text("example.com"))
                #if os(iOS)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .submitLabel(.next)
                .onSubmit { focusedLinkField = .label }
                #endif
                .autocorrectionDisabled()
                .focused($focusedLinkField, equals: .address)
        }
        VStack(alignment: .leading, spacing: 6) {
            Label("Display text", systemImage: "textformat")
                .font(.subheadline.bold())
            TextField("Display text", text: $linkLabel, prompt: Text("Optional"))
                .focused($focusedLinkField, equals: .label)
                #if os(iOS)
                .submitLabel(.done)
                .onSubmit { insertLink() }
                #endif
        }
    }

    @ViewBuilder
    private var linkFeedback: some View {
        if linkSource != viewModel.text {
            Label("The note changed. Cancel and select the text again.", systemImage: "exclamationmark.triangle")
        } else if case let .link(label, destination) = linkCommand {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: label)
                    .font(.body)
                    .underline()
                    .foregroundStyle(.tint)
                    .lineLimit(2)
                Text(verbatim: destination)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        } else if FormatCommand.webLink(label: "", address: linkAddress) != nil {
            Text("Use one line of display text without a closing bracket (]).")
        } else if !linkAddress.isEmpty {
            Text("Enter a web address such as example.com.")
        } else {
            Text("Leave display text blank to show the web address.")
                .foregroundStyle(.secondary)
        }
    }

    private var cancelLink: some View {
        Button("Cancel", role: .cancel) { addingLink = false }
            .keyboardShortcut(.cancelAction)
    }

    private var addLink: some View {
        Button("Add Link", action: insertLink)
            .keyboardShortcut(.defaultAction)
            .disabled(linkCommand == nil)
    }

    private func insertLink() {
        guard let command = linkCommand else { return }
        viewModel.selection = linkSelection
        viewModel.apply(command)
        addingLink = false
    }

    private var linkCommand: FormatCommand? {
        guard linkSource == viewModel.text else { return nil }
        return .webLink(label: linkLabel, address: linkAddress)
    }

    @ViewBuilder
    private var formatButtons: some View {
        Button("Heading", systemImage: "number") { viewModel.apply(.heading) }
        Button("Bold", systemImage: "bold") { viewModel.apply(.bold) }
            .keyboardShortcut("b")
        Button("Italic", systemImage: "italic") { viewModel.apply(.italic) }
            .keyboardShortcut("i")
        Button("Add Link", systemImage: "link") {
            linkSource = viewModel.text
            linkSelection = viewModel.selection
            guard let range = Range(linkSelection, in: linkSource) else { return }
            linkLabel = String(linkSource[range])
            linkAddress = LinkText.host(of: linkLabel) == nil ? "" : linkLabel
            addingLink = true
        }
        .keyboardShortcut("k")
        Button("Checklist", systemImage: "checklist") { viewModel.apply(.checkbox) }
        #if os(iOS)
        Button("Drawing", systemImage: "pencil.tip.crop.circle.badge.plus") {
            guard let drawing = viewModel.insertDrawing() else { return }
            if editsDrawingsInline {
                viewModel.activeDrawingID = drawing.id
            } else {
                editingDrawing = drawing
            }
        }
        #endif
    }
}

private nonisolated struct SharedPage: Transferable {
    let format: PageExport
    let title: String
    let text: String
    let drawingPNG: @MainActor @Sendable (UUID) -> Data?
    let pageImage: @MainActor @Sendable (UUID) -> PageImage?

    var filename: String { format.filename(title: title) }

    static var transferRepresentation: some TransferRepresentation {
        representation(.plain, type: .plainText)
        representation(.markdown, type: UTType(filenameExtension: "md") ?? .plainText)
        representation(.html, type: .html)
    }

    private static func representation(_ format: PageExport, type: UTType) -> some TransferRepresentation<SharedPage> {
        FileRepresentation(exportedContentType: type) { (page: SharedPage) in
            // Defer drawing lookups and rasterization until the share destination requests HTML.
            var images: [UUID: Data] = [:]
            var pictures: [UUID: PageImage] = [:]
            if format == .html {
                for id in Set(DrawingReference.drawingIDs(in: page.text)) {
                    try Task.checkCancellation()
                    images[id] = await page.drawingPNG(id)
                }
                for id in Set(ImageReference.imageIDs(in: page.text)) {
                    try Task.checkCancellation()
                    pictures[id] = await page.pageImage(id)
                }
            }
            let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let url = directory.appending(path: page.filename)
            try page.format.contents(text: page.text, title: page.title, drawingPNGs: images, images: pictures)
                .write(to: url, atomically: true, encoding: .utf8)
            return SentTransferredFile(url)
        }
        .exportingCondition { $0.format == format }
    }
}
