#if os(iOS)
import JustClipDomain
import JustClipPresentation
import PencilKit
import UIKit

/// Keeps a live ``InlineDrawingView`` over every drawing line in the text view.
///
/// - Positions each canvas from the drawing paragraph's layout fragment.
/// - Saves strokes (debounced) and heights back through the ViewModel.
/// - Follows `EditorViewModel.activeDrawingID`: the active block gets the tool picker.
/// - Keeps a "blank" Pencil-only canvas in the empty space below the text.
///   The first stroke there turns it into a new drawing, so that stroke isn't lost.
@MainActor
final class InlineDrawingController: NSObject, PKCanvasViewDelegate, UIScribbleInteractionDelegate {
    private weak var textView: UITextView?
    private let viewModel: EditorViewModel
    private let toolPicker = PKToolPicker()
    var onExpand: (ExpandedDrawing) -> Void = { _ in }

    private var blocks: [UUID: InlineDrawingView] = [:]
    private var blank: InlineDrawingView?
    private var pendingSaves: [UUID: Task<Void, Never>] = [:]
    private var isLoadingStrokes = false

    init(textView: UITextView, viewModel: EditorViewModel) {
        self.textView = textView
        self.viewModel = viewModel
        super.init()
        // Each page gets a new controller. Don't restore another page's eraser
        // before the first Pencil stroke can turn blank space into a drawing.
        toolPicker.stateAutosaveName = nil
        if let pen = toolPicker.toolItems.first(where: { ($0 as? PKToolPickerInkingItem)?.inkingTool.inkType == .pen }) {
            toolPicker.selectedToolItem = pen
        }
        textView.addInteraction(UIScribbleInteraction(delegate: self))
    }

    // Scribble can claim Pencil strokes for a nearby text line before PencilKit
    // sees them. Reserve even idle and blank canvases, including the first stroke.
    func scribbleInteraction(_ interaction: UIScribbleInteraction, shouldBeginAt location: CGPoint) -> Bool {
        guard let textView, interaction.view === textView else { return false }
        // The location and the blocks' frames are both in text view coordinates.
        if blank?.frame.contains(location) == true { return false }
        return !blocks.values.contains { $0.frame.contains(location) }
    }

    // MARK: - Layout

    /// Puts every canvas over its drawing line. Call after text or width changes.
    func layout() {
        guard let textView, let layoutManager = textView.textLayoutManager else { return }
        let inset = textView.textContainerInset
        var seen = Set<UUID>()
        var textBottom: CGFloat = 0

        // Pages are short, so laying out the whole document is cheap and keeps every
        // canvas in the right place. Revisit (viewport-only) if pages get long.
        layoutManager.enumerateTextLayoutFragments(from: layoutManager.documentRange.location, options: [.ensuresLayout]) { fragment in
            textBottom = max(textBottom, fragment.layoutFragmentFrame.maxY)
            guard let fragment = fragment as? MarkdownLayoutFragment,
                  let decoration = fragment.decoration,
                  case .drawing(let id) = decoration.kind,
                  let drawingFrame = fragment.drawingFrame else { return true }

            let frame = drawingFrame
                .offsetBy(dx: fragment.layoutFragmentFrame.minX + inset.left, dy: fragment.layoutFragmentFrame.minY + inset.top)
                .integral
            let block = blocks[id] ?? makeBlock(for: id)
            if block.frame != frame {
                let resized = block.frame.size != frame.size
                block.frame = frame
                if resized { redraw(block) }
            }
            seen.insert(id)
            return true
        }

        // Drawing lines that were deleted.
        for (id, block) in blocks where !seen.contains(id) {
            remove(block, id: id)
            if viewModel.activeDrawingID == id { viewModel.activeDrawingID = nil }
        }

        layoutBlankCanvas(below: textBottom + inset.top)
    }

    private func layoutBlankCanvas(below top: CGFloat) {
        guard let textView else { return }
        let blank = self.blank ?? makeBlankCanvas()
        let y = top + 12
        let height = max(textView.bounds.height - y - textView.textContainerInset.bottom, Self.blankMinimumHeight)
        let frame = CGRect(
            x: textView.textContainerInset.left + textView.textContainer.lineFragmentPadding,
            y: y,
            width: max(textView.bounds.width - textView.textContainerInset.left - textView.textContainerInset.right - 2 * textView.textContainer.lineFragmentPadding, 0),
            height: height
        ).integral
        if blank.frame != frame { blank.frame = frame }
    }

    private static let blankMinimumHeight: CGFloat = 200

    // MARK: - Active block

    /// Mirrors `viewModel.activeDrawingID` onto the canvases.
    func setActive(_ id: UUID?) {
        for (blockID, block) in blocks {
            let isActive = blockID == id
            guard block.isActive != isActive else { continue }
            block.isActive = isActive
            if isActive {
                toolPicker.setVisible(true, forFirstResponder: block.canvas)
                block.canvas.becomeFirstResponder()
                textView?.scrollRectToVisible(block.frame, animated: true)
            } else {
                block.canvas.resignFirstResponder()
                saveNow(blockID)
            }
        }
    }

    /// Leaving the page can tear down the canvases before the debounce fires.
    func flushPendingSaves() {
        for id in Array(pendingSaves.keys) {
            saveNow(id)
        }
    }

    // MARK: - Syncing with the store

    /// Picks up strokes and heights saved elsewhere (another device, the expanded canvas).
    /// Skips the block being drawn in, so a sync never yanks strokes from under the Pencil.
    func reloadFromStore() {
        for (id, block) in blocks where !block.isActive && pendingSaves[id] == nil {
            guard let drawing = viewModel.drawing(id: id),
                  drawing.strokeData != block.canvas.drawing.dataRepresentation() else { continue }
            load(drawing, into: block)
        }
    }

    // MARK: - PKCanvasViewDelegate

    func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) {
        // Starting to draw on an idle block makes it the active one.
        guard let id = id(of: canvasView), viewModel.activeDrawingID != id else { return }
        viewModel.activeDrawingID = id
    }

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        guard !isLoadingStrokes else { return }
        if let blank, canvasView === blank.canvas {
            promoteBlankCanvas()
            return
        }
        guard let id = id(of: canvasView) else { return }
        scheduleSave(id)
    }

    // MARK: - Private

    private func makeBlock(for id: UUID) -> InlineDrawingView {
        let block = InlineDrawingView()
        configure(block)
        if let drawing = viewModel.drawing(id: id) {
            load(drawing, into: block)
        }
        bind(block, to: id)
        blocks[id] = block
        return block
    }

    private func configure(_ block: InlineDrawingView) {
        block.canvas.addInteraction(UIScribbleInteraction(delegate: self))
        block.canvas.delegate = self
        // The blank canvas accepts strokes before the palette is visible.
        if let ink = toolPicker.selectedToolItem as? PKToolPickerInkingItem {
            block.canvas.tool = ink.inkingTool
        }
        toolPicker.addObserver(block.canvas)
        textView?.addSubview(block)
        // Give ink priority over page scrolling only for touches the canvas accepts.
        textView?.panGestureRecognizer.require(toFail: block.canvas.drawingGestureRecognizer)
    }

    private func bind(_ block: InlineDrawingView, to id: UUID) {
        block.canvas.accessibilityLabel = String(localized: "Drawing")
        block.onExpand = { [weak self] in
            guard let self else { return }
            // Commit pending strokes before the expanded editor reads the record.
            self.setActive(nil)
            self.viewModel.activeDrawingID = nil
            self.onExpand(ExpandedDrawing(drawing: self.viewModel.editableDrawing(id: id), toolPicker: self.toolPicker))
        }
        block.onDone = { [weak self] in
            self?.viewModel.activeDrawingID = nil
        }
        block.onResize = { [weak self, weak block] height, isFinal in
            guard let self, let block else { return }
            block.frame.size.height = height
            if isFinal { self.saveHeight(height, for: id) }
        }
    }

    private func makeBlankCanvas() -> InlineDrawingView {
        let blank = InlineDrawingView()
        configure(blank)
        blank.canvas.accessibilityLabel = String(localized: "Draw here with Apple Pencil to add a drawing")

        // The text view only places its cursor for touches on its own text, and this
        // canvas sits on top of the empty space below the text. So a finger (or
        // trackpad) tap here does what tapping below the text normally does: put the
        // cursor at the end. The Pencil still draws.
        let tap = UITapGestureRecognizer(target: self, action: #selector(blankSpaceTapped))
        tap.allowedTouchTypes = [UITouch.TouchType.direct.rawValue, UITouch.TouchType.indirectPointer.rawValue].map(NSNumber.init)
        blank.addGestureRecognizer(tap)

        self.blank = blank
        return blank
    }

    @objc private func blankSpaceTapped() {
        guard let textView else { return }
        if viewModel.activeDrawingID != nil { viewModel.activeDrawingID = nil }
        textView.becomeFirstResponder()
        let end = (textView.text as NSString).length
        textView.selectedRange = NSRange(location: end, length: 0)
    }

    /// The Pencil drew in the blank space: make that canvas a real drawing at the end of the page.
    private func promoteBlankCanvas() {
        guard let blank, !blank.canvas.drawing.strokes.isEmpty else { return }
        let strokes = blank.canvas.drawing
        let height = min(max(Drawing.defaultHeight, strokes.bounds.maxY + 24), InlineDrawingView.maximumHeight)
        guard let drawing = viewModel.appendDrawing(strokeData: strokes.dataRepresentation(), height: height) else { return }

        // The same canvas keeps going, so the Pencil can carry on without a hitch.
        self.blank = nil
        blocks[drawing.id] = blank
        bind(blank, to: drawing.id)
        viewModel.activeDrawingID = drawing.id
    }

    private func load(_ drawing: Drawing, into block: InlineDrawingView) {
        var strokes = (try? PKDrawing(data: drawing.strokeData)) ?? PKDrawing()
        if strokes.overflows(height: CGFloat(drawing.height)) {
            // Drawn somewhere bigger (an older sheet, another device): move it into the
            // block and save, so every device sees the same thing.
            let fitted = strokes.fittedToBlock()
            strokes = fitted.drawing
            var updated = drawing
            updated.strokeData = strokes.dataRepresentation()
            updated.height = Double(fitted.height)
            updated.modifiedAt = .now
            Task { @MainActor [viewModel] in viewModel.save(updated) }
        }
        isLoadingStrokes = true
        block.canvas.drawing = strokes
        isLoadingStrokes = false
    }

    /// A canvas that gets its strokes before it has its final size sometimes shows
    /// nothing until the strokes change. Hand them over again once it's laid out.
    private func redraw(_ block: InlineDrawingView) {
        guard !block.isActive else { return }
        let strokes = block.canvas.drawing
        guard !strokes.strokes.isEmpty else { return }
        // The canvas takes the block's size in layoutSubviews.
        block.layoutIfNeeded()
        isLoadingStrokes = true
        block.canvas.drawing = PKDrawing()
        block.canvas.drawing = strokes
        isLoadingStrokes = false
    }

    private func remove(_ block: InlineDrawingView, id: UUID) {
        pendingSaves[id]?.cancel()
        pendingSaves[id] = nil
        toolPicker.removeObserver(block.canvas)
        block.canvas.resignFirstResponder()
        block.removeFromSuperview()
        blocks[id] = nil
    }

    private func id(of canvas: PKCanvasView) -> UUID? {
        blocks.first { $0.value.canvas === canvas }?.key
    }

    private func scheduleSave(_ id: UUID) {
        pendingSaves[id]?.cancel()
        pendingSaves[id] = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            self?.saveNow(id)
        }
    }

    private func saveNow(_ id: UUID) {
        pendingSaves[id]?.cancel()
        pendingSaves[id] = nil
        guard let block = blocks[id] else { return }
        var drawing = viewModel.editableDrawing(id: id)
        let data = block.canvas.drawing.dataRepresentation()
        guard data != drawing.strokeData else { return }
        drawing.strokeData = data
        drawing.modifiedAt = .now
        viewModel.save(drawing)
    }

    private func saveHeight(_ height: CGFloat, for id: UUID) {
        saveNow(id)
        var drawing = viewModel.editableDrawing(id: id)
        guard drawing.height != Double(height) else { return }
        drawing.height = Double(height)
        drawing.modifiedAt = .now
        viewModel.save(drawing)
    }
}
#endif
