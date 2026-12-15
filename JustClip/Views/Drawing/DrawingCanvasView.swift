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

/// Temporary full-screen drawing editor (see ``DrawingCanvasView``).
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
            DrawingCanvasView(strokeData: $drawing.strokeData)
                .ignoresSafeArea()
                .navigationTitle("Drawing")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") {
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
