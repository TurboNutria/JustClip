import JustClipDomain
import JustClipPresentation
import SwiftUI
import UniformTypeIdentifiers

struct EditorScreen: View {
    @Environment(\.notebook) private var notebook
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
            .background(notebook.background.ignoresSafeArea())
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

    private var linkForm: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Add Link").font(.headline)
            TextField("Web address", text: $linkAddress)
                #if os(iOS)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                #endif
                .autocorrectionDisabled()
            TextField("Display text (optional)", text: $linkLabel)
            if linkSource != viewModel.text {
                Text("The note changed. Cancel and select the text again.")
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { addingLink = false }
                    .keyboardShortcut(.cancelAction)
                Button("Add Link") {
                    guard let command = linkCommand else { return }
                    viewModel.selection = linkSelection
                    viewModel.apply(command)
                    addingLink = false
                }
                .keyboardShortcut(.defaultAction)
                .disabled(linkCommand == nil)
            }
        }
        .textFieldStyle(.roundedBorder)
        .padding(24)
        #if os(macOS)
        .frame(width: 380)
        #else
        .presentationDetents([.medium, .large])
        #endif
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
