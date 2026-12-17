#if os(macOS)
import AppKit
import JustClipDomain
import JustClipPresentation
import SwiftUI

/// The menu bar icon and its quick-add popover.
///
/// This is AppKit rather than SwiftUI's `MenuBarExtra` because a `MenuBarExtra` can't
/// be opened from code, and the global hotkey needs to open it.
@MainActor
final class MenuBarController: NSObject, NSPopoverDelegate {
    private let repository: any PageRepository
    private let settings: AppSettings
    private let openMainWindow: () -> Void
    private let openPage: (Page.ID) -> Void
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()
    private var hotKey: GlobalHotKey?
    private var settingsObservation: Task<Void, Never>?

    init(
        repository: any PageRepository,
        settings: AppSettings,
        openMainWindow: @escaping () -> Void,
        openPage: @escaping (Page.ID) -> Void
    ) {
        self.repository = repository
        self.settings = settings
        self.openMainWindow = openMainWindow
        self.openPage = openPage
        super.init()

        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "scissors", accessibilityDescription: "ScratchClip")
            button.target = self
            button.action = #selector(toggle)
        }

        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self

        hotKey = GlobalHotKey { [weak self] in self?.toggle() }
        followSettings()
    }

    /// Registers the shortcut from Settings, and again whenever it changes. Pauses it
    /// while Settings records a new one, so pressing the old one doesn't open quick add.
    private func followSettings() {
        let settings = settings
        settingsObservation = Task { [weak self] in
            let changes = Observations { (settings.quickAddShortcut, settings.isRecordingShortcut) }
            for await (combo, isRecording) in changes {
                guard let self else { return }
                if isRecording {
                    self.hotKey?.unregister()
                } else {
                    settings.isShortcutAvailable = self.hotKey?.register(combo) ?? false
                }
                self.statusItem.button?.toolTip = String(localized: "Quick add to ScratchClip (\(KeyName.display(combo)))")
            }
        }
    }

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
                },
                onOpenPage: { [weak self] id in
                    self?.close()
                    self?.openPage(id)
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
