import JustClipDomain
import JustClipPresentation
import SwiftUI

struct EditorScreen: View {
    @Environment(\.notebook) private var notebook
    @State private var viewModel: EditorViewModel
    @State private var editingDrawing: Drawing?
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
            ShareLink(item: viewModel.text) {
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

    /// iPad edits drawings in place; iPhone (no Pencil, small screen) uses a full-screen sheet.
    private var editsDrawingsInline: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .pad
        #else
        false
        #endif
    }

    @ViewBuilder
    private var formatButtons: some View {
        Button("Heading", systemImage: "number") { viewModel.apply(.heading) }
        Button("Bold", systemImage: "bold") { viewModel.apply(.bold) }
            .keyboardShortcut("b")
        Button("Italic", systemImage: "italic") { viewModel.apply(.italic) }
            .keyboardShortcut("i")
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
