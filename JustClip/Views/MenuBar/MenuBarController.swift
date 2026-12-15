#if os(macOS)
import AppKit
import JustClipDomain
import SwiftUI

/// The menu bar icon and its quick-add popover.
///
/// This is AppKit rather than SwiftUI's `MenuBarExtra` because a `MenuBarExtra` can't
/// be opened from code, and the global hotkey needs to open it.
@MainActor
final class MenuBarController: NSObject, NSPopoverDelegate {
    private let repository: any PageRepository
    private let openMainWindow: () -> Void
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()
    private var hotKey: GlobalHotKey?

    init(repository: any PageRepository, openMainWindow: @escaping () -> Void) {
        self.repository = repository
        self.openMainWindow = openMainWindow
        super.init()

        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "scissors", accessibilityDescription: "JustClip")
            button.toolTip = String(localized: "Quick add to JustClip (\(GlobalHotKey.Shortcut.quickAdd.displayName))")
            button.target = self
            button.action = #selector(toggle)
        }

        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self

        hotKey = GlobalHotKey(.quickAdd) { [weak self] in self?.toggle() }
    }

    /// False when another app already owns the shortcut; the menu bar icon still works.
    var isHotKeyRegistered: Bool { hotKey != nil }

    @objc func toggle() {
        popover.isShown ? close() : show()
    }

    func show() {
        guard let button = statusItem.button else { return }
        // A fresh view each time: empty field, current pages, clipboard suggestion.
        popover.contentViewController = NSHostingController(
            rootView: QuickAddView(
                repository: repository,
                onFinish: { [weak self] in self?.close() },
                onOpenApp: { [weak self] in
                    self?.close()
                    self?.openMainWindow()
                }
            )
        )
        // The app has to be active for the text field to get keyboard focus.
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    func close() {
        popover.performClose(nil)
    }

    func popoverDidClose(_ notification: Notification) {
        popover.contentViewController = nil
    }
}
#endif
