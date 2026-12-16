#if os(macOS)
import AppKit

/// Makes ⌘F (Edit ▸ Find ▸ Find…) useful everywhere in the window.
///
/// Find travels the responder chain. In the editor, the text view takes it and shows
/// its find bar. Anywhere else (the page list, or nothing focused) no view handles it,
/// so it reaches the app delegate, which moves to the sidebar's page search instead
/// of beeping.
final class MacAppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    /// Puts the cursor in the sidebar's search field. Set by `JustClipApp`.
    var searchPages: () -> Void = {}

    @objc func performTextFinderAction(_ sender: Any?) {
        guard Self.isShowFind(sender) else { return }
        searchPages()
    }

    /// The older Find action, which some menus still send.
    @objc func performFindPanelAction(_ sender: Any?) {
        guard Self.isShowFind(sender) else { return }
        searchPages()
    }

    /// Only "Find…" means anything outside a text view; Find Next, Use Selection for
    /// Find and the rest stay disabled there.
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(performTextFinderAction(_:)), #selector(performFindPanelAction(_:)):
            Self.isShowFind(menuItem)
        default:
            true
        }
    }

    private static func isShowFind(_ sender: Any?) -> Bool {
        guard let item = sender as? NSValidatedUserInterfaceItem else { return true }
        return item.tag == NSTextFinder.Action.showFindInterface.rawValue
            || item.tag == NSFindPanelAction.showFindPanel.rawValue
    }
}
#endif
