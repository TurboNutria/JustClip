#if os(iOS)
import JustClipDomain
import PencilKit
import SwiftUI

/// Expanded editor for an existing inline drawing.
struct DrawingCanvasView: UIViewRepresentable {
    @Binding var strokeData: Data
    let picker: PKToolPicker

    func makeCoordinator() -> Coordinator { Coordinator(strokeData: $strokeData) }

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        canvas.delegate = context.coordinator
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.drawing = (try? PKDrawing(data: strokeData)) ?? PKDrawing()
        canvas.drawingPolicy = .default

        picker.addObserver(canvas)
        picker.setVisible(true, forFirstResponder: canvas)
        Task { @MainActor in canvas.becomeFirstResponder() }
        return canvas
    }

    func updateUIView(_ canvas: PKCanvasView, context: Context) {}

    final class Coordinator: NSObject, PKCanvasViewDelegate {
        @Binding var strokeData: Data

        init(strokeData: Binding<Data>) {
            _strokeData = strokeData
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            strokeData = canvasView.drawing.dataRepresentation()
        }
    }
}

extension PKDrawing {
    static let blockMargin: CGFloat = 16

    /// Strokes are stored in the drawing block's own coordinates (top-left of the block).
    /// This moves them there and returns the block height they need.
    func fittedToBlock(minimumHeight: CGFloat = InlineDrawingView.minimumHeight) -> (drawing: PKDrawing, height: CGFloat) {
        guard !strokes.isEmpty else { return (self, max(minimumHeight, CGFloat(Drawing.defaultHeight))) }
        let bounds = self.bounds
        let shift = CGAffineTransform(
            translationX: Self.blockMargin - bounds.minX,
            y: Self.blockMargin - bounds.minY
        )
        let height = min(max(bounds.height + 2 * Self.blockMargin, minimumHeight), InlineDrawingView.maximumHeight)
        return (transformed(using: shift), height)
    }

    /// True when the strokes spill outside a block of this size.
    func overflows(height: CGFloat) -> Bool {
        guard !strokes.isEmpty else { return false }
        let bounds = self.bounds
        return bounds.minX < 0 || bounds.minY < 0 || bounds.maxY > height
    }
}

/// Keep the same palette when moving between inline and full-screen editing.
struct ExpandedDrawing: Identifiable {
    let drawing: Drawing
    let toolPicker: PKToolPicker
    var id: UUID { drawing.id }
}

/// Optional full-screen drawing editor.
struct DrawingSheet: View {
    let toolPicker: PKToolPicker
    @State private var drawing: Drawing
    let onSave: (Drawing) -> Void
    @Environment(\.dismiss) private var dismiss

    init(_ expanded: ExpandedDrawing, onSave: @escaping (Drawing) -> Void) {
        toolPicker = expanded.toolPicker
        _drawing = State(initialValue: expanded.drawing)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            // Strokes are stored at the block's top-left, so the canvas must start
            // below the navigation bar or saved drawings open hidden under the title.
            DrawingCanvasView(strokeData: $drawing.strokeData, picker: toolPicker)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle("Drawing")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") {
                            // The sheet's canvas is much bigger than the block; store the
                            // strokes in block coordinates so they line up inline.
                            if let strokes = try? PKDrawing(data: drawing.strokeData),
                               strokes.overflows(height: CGFloat(drawing.height)) {
                                let fitted = strokes.fittedToBlock(minimumHeight: CGFloat(drawing.height))
                                drawing.strokeData = fitted.drawing.dataRepresentation()
                                drawing.height = Double(fitted.height)
                            }
                            drawing.modifiedAt = .now
                            onSave(drawing)
                            dismiss()
                        }
                    }
                }
        }
    }
}
#endif
