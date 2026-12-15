import JustClipDomain
import JustClipPresentation
import SwiftUI

// The editor wraps the system text view (TextKit 2) rather than SwiftUI's TextEditor:
// hiding markdown, drawing checkboxes and embedding drawings need layout control
// TextEditor doesn't give. It also keeps Scribble working on iPad.
//
// Both platforms share `MarkdownEditorCore` (styling, decorations, hit testing) and the
// pure editing rules in `MarkdownEditing` (cursor, delete, Return).

#if os(iOS)
import UIKit

struct MarkdownTextView: UIViewRepresentable {
    @Environment(\.notebook) private var notebook
    let viewModel: EditorViewModel
    var autoFocus = false
    /// iPad: drawings are live canvases edited in place. iPhone: tapping one calls `onOpenDrawing`.
    var editsDrawingsInline = false
    var onOpenDrawing: (UUID) -> Void = { _ in }

    func makeCoordinator() -> Coordinator { Coordinator(viewModel: viewModel, editsDrawingsInline: editsDrawingsInline) }

    func makeUIView(context: Context) -> UITextView {
        let textView = MarkdownUITextView(usingTextLayoutManager: true)
        textView.backgroundColor = .clear
        textView.alwaysBounceVertical = true
        textView.keyboardDismissMode = .interactive
        textView.textContainerInset = UIEdgeInsets(top: 8, left: 16, bottom: 32, right: 16)
        textView.typingAttributes = context.coordinator.core.typingAttributes
        context.coordinator.configure(textView)
        textView.focusWhenShown = autoFocus
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        context.coordinator.onOpenDrawing = onOpenDrawing
        // Reading these registers observation, so SwiftUI calls us when the
        // ViewModel changes them (toolbar commands, iCloud updates, drawing saves).
        context.coordinator.sync(
            text: viewModel.text,
            change: viewModel.lastTextChange,
            selection: viewModel.selection,
            drawingRevision: viewModel.drawingRevision,
            activeDrawingID: viewModel.activeDrawingID,
            ink: PlatformColor(notebook.ink), accent: viewModel.page.displayColor.platformColor
        )
    }

    final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        let viewModel: EditorViewModel
        let core: MarkdownEditorCore
        let editsDrawingsInline: Bool
        var onOpenDrawing: (UUID) -> Void = { _ in }

        private weak var textView: UITextView?
        private var drawings: InlineDrawingController?
        private var previousSelection = NSRange(location: 0, length: 0)
        private var drawingRevision = -1
        private var isAdjusting = false
        private var layoutScheduled = false

        init(viewModel: EditorViewModel, editsDrawingsInline: Bool) {
            self.viewModel = viewModel
            self.editsDrawingsInline = editsDrawingsInline
            // A live canvas shows the strokes on iOS, so no images are rendered here.
            core = MarkdownEditorCore(drawingImages: DrawingImageProvider(rendersImages: false) { [viewModel] in viewModel.drawing(id: $0) })
        }

        func configure(_ textView: MarkdownUITextView) {
            self.textView = textView
            textView.delegate = self
            core.attach(to: textView.textStorage, layoutManager: textView.textLayoutManager)
            textView.text = viewModel.text
            drawingRevision = viewModel.drawingRevision

            drawings = InlineDrawingController(
                textView: textView,
                viewModel: viewModel,
                startsDrawingsInBlankSpace: editsDrawingsInline
            )
            textView.onSizeChange = { [weak self] in self?.scheduleDrawingLayout() }
            textView.accessibilityActionsProvider = { [weak self] in self?.accessibilityActions() ?? [] }
            scheduleDrawingLayout()

            let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
            tap.delegate = self
            textView.addGestureRecognizer(tap)
        }

        /// Applies ViewModel changes as the smallest possible edit, so nothing jumps.
        /// Commands go on the undo stack; see `TextChange` for the rest.
        func sync(text: String, change: TextChange, selection: NSRange, drawingRevision revision: Int, activeDrawingID: UUID?, ink: UIColor, accent: UIColor) {
            guard let textView else { return }
            if accent != core.accentColor || ink != core.ink {
                core.ink = ink
                // The page's colour: cursor, selection and links, then checked boxes.
                core.accentColor = accent
                textView.tintColor = accent
                core.restyleAll(textView.textStorage)
            }
            if let edit = TextDiff.minimalEdit(from: textView.text, to: text) {
                isAdjusting = true
                switch change {
                case .command(let command):
                    replaceUndoably(edit.range, with: edit.replacement, actionName: command.undoActionName, in: textView)
                case .typing:
                    // A same-length fix-up of what was just typed (a pasted drawing's new
                    // ID). Existing undo entries still line up, so it doesn't get its own.
                    textView.textStorage.replaceCharacters(in: edit.range, with: edit.replacement)
                case .external:
                    textView.textStorage.replaceCharacters(in: edit.range, with: edit.replacement)
                    // The history describes text that's no longer there; undoing it would garble the page.
                    textView.undoManager?.removeAllActions()
                }
                textView.selectedRange = clamped(selection, in: textView)
                previousSelection = textView.selectedRange
                isAdjusting = false
                scheduleDrawingLayout()
            } else if textView.selectedRange != selection {
                isAdjusting = true
                textView.selectedRange = clamped(selection, in: textView)
                previousSelection = textView.selectedRange
                isAdjusting = false
            }
            if revision != drawingRevision {
                drawingRevision = revision
                core.drawingImages.invalidate()
                core.restyleAll(textView.textStorage)
                drawings?.reloadFromStore()
                scheduleDrawingLayout()
            }
            drawings?.setActive(activeDrawingID)
        }

        /// Canvases follow the text layout, which TextKit updates after the current edit.
        private func scheduleDrawingLayout() {
            guard !layoutScheduled else { return }
            layoutScheduled = true
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.layoutScheduled = false
                self.drawings?.layout()
                self.drawings?.setActive(self.viewModel.activeDrawingID)
            }
        }

        // MARK: UITextViewDelegate

        func textViewDidChange(_ textView: UITextView) {
            guard !isAdjusting else { return }
            viewModel.editorDidChangeText(textView.text)
            scheduleDrawingLayout()
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            // Typing again ends drawing mode.
            if viewModel.activeDrawingID != nil { viewModel.activeDrawingID = nil }
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            guard !isAdjusting, textView.markedTextRange == nil else { return }
            let snapped = MarkdownEditing.snappedSelection(textView.selectedRange, previous: previousSelection, in: textView.text)
            if snapped != textView.selectedRange {
                isAdjusting = true
                textView.selectedRange = snapped
                isAdjusting = false
            }
            previousSelection = snapped
            viewModel.selection = snapped
            // Styling comes from the markdown, not from the character before the cursor.
            // Without this, the empty line after a drawing gets the drawing's line height
            // (a cursor hundreds of points tall).
            textView.typingAttributes = core.typingAttributes
        }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            guard !isAdjusting, textView.markedTextRange == nil else { return true }

            if text == "\n", let edit = MarkdownEditing.newlineEdit(replacing: range, in: textView.text) {
                apply(edit, to: textView)
                return false
            }

            if text.isEmpty, range.length == 1 {
                let selection = textView.selectedRange
                let isBackward = selection.length == 0 && selection.location == range.location + 1
                let expanded = MarkdownEditing.expandedDeletion(range, in: textView.text, isBackward: isBackward)
                if expanded != range {
                    apply(.init(range: expanded, replacement: "", selection: NSRange(location: expanded.location, length: 0)), to: textView)
                    return false
                }
            }
            return true
        }

        private func apply(_ edit: MarkdownEditing.Edit, to textView: UITextView) {
            guard edit.range.length > 0 || !edit.replacement.isEmpty,
                  let start = textView.position(from: textView.beginningOfDocument, offset: edit.range.location),
                  let end = textView.position(from: start, offset: edit.range.length),
                  let range = textView.textRange(from: start, to: end) else { return }
            isAdjusting = true
            // Going through UITextInput keeps the edit on the undo stack.
            textView.replace(range, withText: edit.replacement)
            textView.selectedRange = clamped(edit.selection, in: textView)
            isAdjusting = false
            previousSelection = textView.selectedRange
            viewModel.editorDidChangeText(textView.text)
            viewModel.selection = textView.selectedRange
        }

        /// Replaces text through UITextInput, which puts it on the text view's undo stack,
        /// as its own step with a name ("Undo Bold").
        private func replaceUndoably(_ range: NSRange, with replacement: String, actionName: String, in textView: UITextView) {
            guard let start = textView.position(from: textView.beginningOfDocument, offset: range.location),
                  let end = textView.position(from: start, offset: range.length),
                  let textRange = textView.textRange(from: start, to: end) else {
                textView.textStorage.replaceCharacters(in: range, with: replacement)
                return
            }
            let undoManager = textView.undoManager
            undoManager?.beginUndoGrouping()
            textView.replace(textRange, withText: replacement)
            undoManager?.endUndoGrouping()
            undoManager?.setActionName(actionName)
        }

        // MARK: Taps on checkboxes and drawings

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            // Buttons inside a drawing block (Done) handle their own taps.
            if touch.view is UIControl { return false }
            // The Pencil draws on drawings; it shouldn't also count as a tap.
            if touch.type == .pencil { return false }
            return hit(at: touch.location(in: textView)) != nil
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            false
        }

        @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
            switch hit(at: gesture.location(in: textView)) {
            case .checkbox(let location):
                viewModel.toggleCheckbox(at: location)
            case .drawing(let id):
                openDrawing(id)
            case nil:
                break
            }
        }

        private func accessibilityActions() -> [UIAccessibilityCustomAction] {
            guard let textView else { return [] }
            return EditorAccessibilityAction.actions(
                for: textView.text,
                toggleCheckbox: { [weak self] location in self?.viewModel.toggleCheckbox(at: location) },
                openDrawing: { [weak self] id in self?.openDrawing(id) }
            ).map { action in
                UIAccessibilityCustomAction(name: action.name) { _ in
                    action.perform()
                    return true
                }
            }
        }

        private func openDrawing(_ id: UUID) {
            if editsDrawingsInline {
                viewModel.activeDrawingID = id
            } else {
                onOpenDrawing(id)
            }
        }

        private func hit(at point: CGPoint) -> MarkdownEditorCore.Hit? {
            guard let textView, let layoutManager = textView.textLayoutManager else { return nil }
            let containerPoint = CGPoint(
                x: point.x - textView.textContainerInset.left,
                y: point.y - textView.textContainerInset.top
            )
            return core.hit(at: containerPoint, in: layoutManager)
        }

        private func clamped(_ range: NSRange, in textView: UITextView) -> NSRange {
            let length = (textView.text as NSString).length
            let location = min(range.location, length)
            return NSRange(location: location, length: min(range.length, length - location))
        }
    }
}

/// UITextView that can take focus as soon as it's on screen. Asking earlier
/// (right after creation) silently fails because it isn't in a window yet.
final class MarkdownUITextView: UITextView {
    var focusWhenShown = false
    var accessibilityActionsProvider: () -> [UIAccessibilityCustomAction] = { [] }

    /// What VoiceOver reads: the page as it looks, not the markdown underneath.
    override var accessibilityValue: String? {
        get { MarkdownSpeech.spokenText(of: text, labels: .app) }
        set {}
    }

    /// "Check eggs", "Edit Drawing"… (see `EditorAccessibilityAction`).
    override var accessibilityCustomActions: [UIAccessibilityCustomAction]? {
        get { accessibilityActionsProvider() }
        set {}
    }
    /// Called when the view's size changes (rotation, split view), so drawings can follow.
    var onSizeChange: () -> Void = {}
    private var lastSize: CGSize = .zero

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != lastSize {
            lastSize = bounds.size
            onSizeChange()
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard focusWhenShown, window != nil else { return }
        focusWhenShown = false
        becomeFirstResponder()
    }
}

#else
import AppKit

struct MarkdownTextView: NSViewRepresentable {
    @Environment(\.notebook) private var notebook
    let viewModel: EditorViewModel
    var autoFocus = false
    /// Unused on macOS: drawings are edited on iPad or iPhone.
    var editsDrawingsInline = false
    var onOpenDrawing: (UUID) -> Void = { _ in }

    func makeCoordinator() -> Coordinator { Coordinator(viewModel: viewModel) }

    func makeNSView(context: Context) -> NSScrollView {
        let textView = MarkdownNSTextView(usingTextLayoutManager: true)
        textView.drawsBackground = false
        textView.isRichText = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.textContainerInset = NSSize(width: 16, height: 16)
        textView.typingAttributes = context.coordinator.core.typingAttributes
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true

        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        scrollView.documentView = textView

        context.coordinator.configure(textView)
        textView.focusWhenShown = autoFocus
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.onOpenDrawing = onOpenDrawing
        context.coordinator.sync(
            text: viewModel.text,
            change: viewModel.lastTextChange,
            selection: viewModel.selection,
            drawingRevision: viewModel.drawingRevision,
            ink: PlatformColor(notebook.ink), accent: viewModel.page.displayColor.platformColor
        )
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        let viewModel: EditorViewModel
        let core: MarkdownEditorCore
        var onOpenDrawing: (UUID) -> Void = { _ in }

        private weak var textView: MarkdownNSTextView?
        private var drawingRevision = -1
        private var isAdjusting = false

        init(viewModel: EditorViewModel) {
            self.viewModel = viewModel
            core = MarkdownEditorCore(drawingImages: DrawingImageProvider(rendersImages: true) { [viewModel] in viewModel.drawing(id: $0) })
        }

        func configure(_ textView: MarkdownNSTextView) {
            self.textView = textView
            textView.delegate = self
            if let storage = textView.textStorage {
                core.attach(to: storage, layoutManager: textView.textLayoutManager)
            }
            textView.string = viewModel.text
            drawingRevision = viewModel.drawingRevision
            textView.clickHandler = { [weak self] point in self?.handleClick(at: point) ?? false }
            textView.accessibilityActionsProvider = { [weak self, weak textView] in
                guard let self, let textView else { return [] }
                // Drawings aren't editable on the Mac, so only checklist actions.
                return EditorAccessibilityAction.actions(
                    for: textView.string,
                    toggleCheckbox: { [weak self] location in self?.viewModel.toggleCheckbox(at: location) },
                    openDrawing: nil
                ).map { action in
                    NSAccessibilityCustomAction(name: action.name) {
                        action.perform()
                        return true
                    }
                }
            }
        }

        func sync(text: String, change: TextChange, selection: NSRange, drawingRevision revision: Int, ink: NSColor, accent: NSColor) {
            guard let textView, let storage = textView.textStorage else { return }
            if accent != core.accentColor || ink != core.ink {
                core.ink = ink
                core.accentColor = accent
                textView.insertionPointColor = accent
                textView.linkTextAttributes = [.foregroundColor: accent, .cursor: NSCursor.pointingHand]
                core.restyleAll(storage)
            }
            if let edit = TextDiff.minimalEdit(from: textView.string, to: text) {
                isAdjusting = true
                switch change {
                case .command(let command):
                    // Start a fresh undo step instead of merging into the typing before it.
                    textView.breakUndoCoalescing()
                    // shouldChangeText registers the undo; didChangeText closes the edit.
                    if textView.shouldChangeText(in: edit.range, replacementString: edit.replacement) {
                        storage.replaceCharacters(in: edit.range, with: edit.replacement)
                        textView.didChangeText()
                    }
                    textView.undoManager?.setActionName(command.undoActionName)
                case .typing:
                    storage.replaceCharacters(in: edit.range, with: edit.replacement)
                case .external:
                    storage.replaceCharacters(in: edit.range, with: edit.replacement)
                    textView.undoManager?.removeAllActions()
                }
                textView.setSelectedRange(clamped(selection, in: textView))
                isAdjusting = false
            } else if textView.selectedRange() != selection {
                isAdjusting = true
                textView.setSelectedRange(clamped(selection, in: textView))
                isAdjusting = false
            }
            if revision != drawingRevision {
                drawingRevision = revision
                core.drawingImages.invalidate()
                core.restyleAll(storage)
            }
        }

        // MARK: NSTextViewDelegate

        func textDidChange(_ notification: Notification) {
            guard !isAdjusting, let textView = notification.object as? NSTextView else { return }
            viewModel.editorDidChangeText(textView.string)
        }

        func textView(_ textView: NSTextView, willChangeSelectionFromCharacterRange old: NSRange, toCharacterRange new: NSRange) -> NSRange {
            guard !isAdjusting, !textView.hasMarkedText() else { return new }
            return MarkdownEditing.snappedSelection(new, previous: old, in: textView.string)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            viewModel.selection = textView.selectedRange()
            // See the iOS coordinator: keep drawing line heights off the empty last line.
            if !textView.hasMarkedText() { textView.typingAttributes = core.typingAttributes }
        }

        func textView(_ textView: NSTextView, shouldChangeTextIn range: NSRange, replacementString text: String?) -> Bool {
            guard !isAdjusting, !textView.hasMarkedText(), let text else { return true }

            if text == "\n", let edit = MarkdownEditing.newlineEdit(replacing: range, in: textView.string) {
                apply(edit, to: textView)
                return false
            }

            if text.isEmpty, range.length == 1 {
                let selection = textView.selectedRange()
                let isBackward = selection.length == 0 && selection.location == range.location + 1
                let expanded = MarkdownEditing.expandedDeletion(range, in: textView.string, isBackward: isBackward)
                if expanded != range {
                    apply(.init(range: expanded, replacement: "", selection: NSRange(location: expanded.location, length: 0)), to: textView)
                    return false
                }
            }
            return true
        }

        private func apply(_ edit: MarkdownEditing.Edit, to textView: NSTextView) {
            guard edit.range.length > 0 || !edit.replacement.isEmpty else { return }
            isAdjusting = true
            // insertText(_:replacementRange:) registers undo and posts textDidChange.
            textView.insertText(edit.replacement, replacementRange: edit.range)
            textView.setSelectedRange(clamped(edit.selection, in: textView))
            isAdjusting = false
            viewModel.editorDidChangeText(textView.string)
            viewModel.selection = textView.selectedRange()
        }

        // MARK: Clicks on checkboxes and drawings

        private func handleClick(at point: CGPoint) -> Bool {
            guard let textView, let layoutManager = textView.textLayoutManager else { return false }
            switch core.hit(at: point, in: layoutManager) {
            case .checkbox(let location):
                viewModel.toggleCheckbox(at: location)
                return true
            case .drawing(let id):
                onOpenDrawing(id)
                return true
            case nil:
                return false
            }
        }

        private func clamped(_ range: NSRange, in textView: NSTextView) -> NSRange {
            let length = (textView.string as NSString).length
            let location = min(range.location, length)
            return NSRange(location: location, length: min(range.length, length - location))
        }
    }
}

/// NSTextView that lets the editor intercept clicks on checkboxes and drawings.
final class MarkdownNSTextView: NSTextView {
    /// Gets the click in text-container coordinates; returns true if it handled it.
    var clickHandler: ((CGPoint) -> Bool)?
    var accessibilityActionsProvider: () -> [NSAccessibilityCustomAction] = { [] }

    /// What VoiceOver reads: the page as it looks, not the markdown underneath.
    override func accessibilityValue() -> String? {
        MarkdownSpeech.spokenText(of: string, labels: .app)
    }

    /// Lines and words VoiceOver reads while moving through the text, without markup.
    override func accessibilityString(for range: NSRange) -> String? {
        guard let raw = super.accessibilityString(for: range) else { return nil }
        return MarkdownSpeech.spokenText(of: raw, labels: .app)
    }

    override func accessibilityCustomActions() -> [NSAccessibilityCustomAction]? {
        accessibilityActionsProvider()
    }
    var focusWhenShown = false

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard focusWhenShown, let window else { return }
        focusWhenShown = false
        window.makeFirstResponder(self)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let origin = textContainerOrigin
        if clickHandler?(CGPoint(x: point.x - origin.x, y: point.y - origin.y)) == true { return }
        super.mouseDown(with: event)
    }
}
#endif
