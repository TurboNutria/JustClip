import Foundation

/// A keyboard shortcut for a system-wide hotkey: a Mac virtual key code plus modifiers.
///
/// Kept free of AppKit/Carbon so the rules can be tested; the app maps it to Carbon
/// constants when registering.
public struct HotKeyCombo: Codable, Equatable, Hashable, Sendable {
    public struct Modifiers: OptionSet, Codable, Hashable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }

        public static let control = Modifiers(rawValue: 1 << 0)
        public static let option = Modifiers(rawValue: 1 << 1)
        public static let shift = Modifiers(rawValue: 1 << 2)
        public static let command = Modifiers(rawValue: 1 << 3)
    }

    /// macOS virtual key code (`kVK_*`).
    public let keyCode: Int
    public let modifiers: Modifiers

    public init(keyCode: Int, modifiers: Modifiers) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// ⌃⌥J. (Not ⌃⌥Space: macOS uses that to switch input sources.)
    public static let quickAddDefault = HotKeyCombo(keyCode: 0x26 /* kVK_ANSI_J */, modifiers: [.control, .option])

    /// A global shortcut needs ⌃, ⌥ or ⌘; with only ⇧ (or nothing) it would fire
    /// while typing in every other app.
    public var isAllowedGlobally: Bool {
        !modifiers.isDisjoint(with: [.control, .option, .command])
    }

    /// Modifier symbols in Apple's standard order: ⌃⌥⇧⌘.
    public var modifierSymbols: String {
        var symbols = ""
        if modifiers.contains(.control) { symbols += "⌃" }
        if modifiers.contains(.option) { symbols += "⌥" }
        if modifiers.contains(.shift) { symbols += "⇧" }
        if modifiers.contains(.command) { symbols += "⌘" }
        return symbols
    }
}
