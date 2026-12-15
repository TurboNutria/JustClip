import JustClipPresentation
import SwiftUI

// The editor wraps the system text view (TextKit 2) rather than SwiftUI's TextEditor,
// because hiding markdown syntax and embedding PencilKit canvases needs layout control
// TextEditor doesn't give. It also keeps Scribble working on iPad.

#if os(iOS)
import UIKit

struct MarkdownTextView: UIViewRepresentable {
    let viewModel: EditorViewModel
    var autoFocus = false

    func makeCoordinator() -> Coordinator { Coordinator(viewModel: viewModel) }

    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView(usingTextLayoutManager: true)
        textView.delegate = context.coordinator
        textView.backgroundColor = .clear
        textView.alwaysBounceVertical = true
        textView.keyboardDismissMode = .interactive
        textView.textContainerInset = UIEdgeInsets(top: 16, left: 12, bottom: 32, right: 12)
        textView.typingAttributes = MarkdownStyler.baseAttributes
        context.coordinator.load(viewModel.text, into: textView)
        if autoFocus {
            Task { @MainActor in textView.becomeFirstResponder() }
        }
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        // Reading `text` and `selection` here makes SwiftUI call us when they change
        // from outside the text view (toolbar commands, iCloud updates).
        let text = viewModel.text
        let selection = viewModel.selection
        if textView.text != text {
            context.coordinator.load(text, into: textView)
        }
        if textView.selectedRange != selection, NSMaxRange(selection) <= (textView.text as NSString).length {
            textView.selectedRange = selection
        }
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        let viewModel: EditorViewModel

        init(viewModel: EditorViewModel) {
            self.viewModel = viewModel
        }

        func load(_ text: String, into textView: UITextView) {
            let selection = textView.selectedRange
            textView.text = text
            MarkdownStyler.style(textView.textStorage)
            let length = (text as NSString).length
            textView.selectedRange = NSRange(location: min(selection.location, length), length: 0)
        }

        func textViewDidChange(_ textView: UITextView) {
            MarkdownStyler.style(textView.textStorage)
            textView.typingAttributes = MarkdownStyler.baseAttributes
            viewModel.text = textView.text
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            viewModel.selection = textView.selectedRange
        }
    }
}

#else
import AppKit

struct MarkdownTextView: NSViewRepresentable {
    let viewModel: EditorViewModel
    var autoFocus = false

    func makeCoordinator() -> Coordinator { Coordinator(viewModel: viewModel) }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        let textView = scrollView.documentView as! NSTextView
        textView.delegate = context.coordinator
        textView.drawsBackground = false
        textView.isRichText = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.textContainerInset = NSSize(width: 16, height: 16)
        textView.typingAttributes = MarkdownStyler.baseAttributes
        scrollView.drawsBackground = false
        context.coordinator.load(viewModel.text, into: textView)
        if autoFocus {
            Task { @MainActor in textView.window?.makeFirstResponder(textView) }
        }
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }
        let text = viewModel.text
        let selection = viewModel.selection
        if textView.string != text {
            context.coordinator.load(text, into: textView)
        }
        if textView.selectedRange() != selection, NSMaxRange(selection) <= (textView.string as NSString).length {
            textView.setSelectedRange(selection)
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        let viewModel: EditorViewModel

        init(viewModel: EditorViewModel) {
            self.viewModel = viewModel
        }

        func load(_ text: String, into textView: NSTextView) {
            let selection = textView.selectedRange()
            textView.string = text
            if let storage = textView.textStorage { MarkdownStyler.style(storage) }
            let length = (text as NSString).length
            textView.setSelectedRange(NSRange(location: min(selection.location, length), length: 0))
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            if let storage = textView.textStorage { MarkdownStyler.style(storage) }
            textView.typingAttributes = MarkdownStyler.baseAttributes
            viewModel.text = textView.string
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            viewModel.selection = textView.selectedRange()
        }
    }
}
#endif
