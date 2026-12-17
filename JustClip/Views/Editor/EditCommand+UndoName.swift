import Foundation
import JustClipDomain
import JustClipPresentation

extension EditCommand {
    /// Shown in the Edit menu and the undo HUD: "Undo Bold", "Redo Insert Drawing".
    var undoActionName: String {
        switch self {
        case .format(.codeBlock): String(localized: "Code Block")
        case .format(.heading): String(localized: "Heading")
        case .format(.link): String(localized: "Add Link")
        case .format(.bold): String(localized: "Bold")
        case .format(.italic): String(localized: "Italic")
        case .format(.checkbox): String(localized: "Checklist")
        case .format(.bullet): String(localized: "Bulleted List")
        case .toggleCheckbox: String(localized: "Check Item")
        case .insertDrawing: String(localized: "Insert Drawing")
        case .insertImage: String(localized: "Insert Image")
        }
    }
}
