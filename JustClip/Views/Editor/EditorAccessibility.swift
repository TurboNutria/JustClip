import Foundation
import JustClipDomain

extension MarkdownSpeech.Labels {
    /// Localized words VoiceOver uses for drawn things.
    static var app: MarkdownSpeech.Labels {
        MarkdownSpeech.Labels(
            checked: String(localized: "checked"),
            unchecked: String(localized: "unchecked"),
            drawing: String(localized: "Drawing"),
            image: String(localized: "Image")
        )
    }
}

/// The custom actions VoiceOver offers on the editor: one per checklist item, and on
/// iOS one per drawing (the drawings are drawn over the text view, where VoiceOver
/// can't reach them as separate elements).
struct EditorAccessibilityAction {
    let name: String
    let perform: () -> Void

    static func actions(
        for text: String,
        toggleCheckbox: @escaping (Int) -> Void,
        openDrawing: ((UUID) -> Void)?
    ) -> [EditorAccessibilityAction] {
        var actions = MarkdownSpeech.checklistItems(in: text).map { item in
            EditorAccessibilityAction(
                name: item.isChecked
                    ? String(localized: "Uncheck \(item.title)")
                    : String(localized: "Check \(item.title)"),
                perform: { toggleCheckbox(item.location) }
            )
        }
        if let openDrawing {
            let drawings = DrawingReference.drawingIDs(in: text)
            for (index, id) in drawings.enumerated() {
                actions.append(EditorAccessibilityAction(
                    name: drawings.count == 1
                        ? String(localized: "Edit Drawing")
                        : String(localized: "Edit Drawing \(index + 1)"),
                    perform: { openDrawing(id) }
                ))
            }
        }
        return actions
    }
}
