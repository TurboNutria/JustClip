#if os(iOS)
import JustClipDomain
import PencilKit
import SwiftUI

/// A PencilKit canvas bound to a drawing's stroke data.
///
/// For now drawings are edited in a sheet. The editor milestone moves this canvas
/// inline into the text view, at the drawing's line.
struct DrawingCanvasView: UIViewRepresentable {
    @Binding var strokeData: Data

    func makeCoordinator() -> Coordinator { Coordinator(strokeData: $strokeData) }

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        canvas.delegate = context.coordinator
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.drawing = (try? PKDrawing(data: strokeData)) ?? PKDrawing()
        // No Pencil on iPhone, so fingers draw there. On iPad the system
        // "Only Draw with Apple Pencil" setting decides.
        canvas.drawingPolicy = UIDevice.current.userInterfaceIdiom == .phone ? .anyInput : .default

        let picker = context.coordinator.toolPicker
        picker.addObserver(canvas)
        picker.setVisible(true, forFirstResponder: canvas)
        Task { @MainActor in canvas.becomeFirstResponder() }
        return canvas
    }

    func updateUIView(_ canvas: PKCanvasView, context: Context) {}

    final class Coordinator: NSObject, PKCanvasViewDelegate {
        let toolPicker = PKToolPicker()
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

/// Full-screen drawing editor, used on iPhone (iPad edits drawings inline).
struct DrawingSheet: View {
    @State private var drawing: Drawing
    let onSave: (Drawing) -> Void
    @Environment(\.dismiss) private var dismiss

    init(drawing: Drawing, onSave: @escaping (Drawing) -> Void) {
        _drawing = State(initialValue: drawing)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            // Strokes are stored at the block's top-left, so the canvas must start
            // below the navigation bar or saved drawings open hidden under the title.
            DrawingCanvasView(strokeData: $drawing.strokeData)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle("Drawing")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") {
                            // The sheet's canvas is much bigger than the block; store the
                            // strokes in block coordinates so they line up inline.
                            if let strokes = try? PKDrawing(data: drawing.strokeData) {
                                let fitted = strokes.fittedToBlock()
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
