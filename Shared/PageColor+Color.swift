import JustClipDomain
import SwiftUI

#if os(iOS)
import UIKit
typealias PlatformColor = UIColor
#else
import AppKit
typealias PlatformColor = NSColor
#endif

// Shared by the app and the widgets (the Shared folder belongs to both targets).

extension PageColor {
    /// System colours, so every page colour adapts to light and dark mode by itself.
    var platformColor: PlatformColor {
        switch self {
        case .orange: .systemOrange
        case .blue: .systemBlue
        case .purple: .systemPurple
        case .green: .systemGreen
        case .yellow: .systemYellow
        case .pink: .systemPink
        case .red: .systemRed
        case .teal: .systemTeal
        }
    }

    var color: Color { Color(platformColor) }

    var name: String {
        switch self {
        case .orange: String(localized: "Orange")
        case .blue: String(localized: "Blue")
        case .purple: String(localized: "Purple")
        case .green: String(localized: "Green")
        case .yellow: String(localized: "Yellow")
        case .pink: String(localized: "Pink")
        case .red: String(localized: "Red")
        case .teal: String(localized: "Teal")
        }
    }
}
