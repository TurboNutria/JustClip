import SwiftUI

/// The notebook look: paper, sidebar and ink colours. Shared by the app and the widgets.
enum NotebookTheme: String, CaseIterable {
    case automatic, parchment, sage, dusk, midnight

    var name: LocalizedStringKey {
        switch self {
        case .automatic: "Automatic"
        case .parchment: "Parchment"
        case .sage: "Sage"
        case .dusk: "Dusk"
        case .midnight: "Midnight"
        }
    }

    var scheme: ColorScheme? {
        switch self {
        case .automatic: nil
        case .parchment, .sage: .light
        case .dusk, .midnight: .dark
        }
    }

    func palette(for scheme: ColorScheme) -> NotebookPalette {
        switch self {
        case .automatic: (scheme == .dark ? Self.midnight : .parchment).palette(for: scheme)
        case .parchment: NotebookPalette(paper: 0xFAF3E5, sidebar: 0xE8DDCB, ink: 0x422E24)
        case .sage: NotebookPalette(paper: 0xE6F0E7, sidebar: 0xCEDFD3, ink: 0x193F36)
        case .dusk: NotebookPalette(paper: 0x302638, sidebar: 0x211A29, ink: 0xFFE8E2)
        case .midnight: NotebookPalette(paper: 0x172231, sidebar: 0x0D1622, ink: 0xDBE9FB)
        }
    }
}

extension NotebookTheme {
    /// Where the app keeps the chosen theme (`@AppStorage`).
    static let storageKey = "notebookTheme"
    /// The app copies the choice into the App Group's defaults under this key, so the
    /// widgets can follow it.
    nonisolated static let sharedKey = "widget.notebookTheme"
}

struct NotebookPalette {
    let paper: Color
    private let sidebar: Color
    let ink: Color

    init(paper: Int, sidebar: Int, ink: Int) {
        func color(_ rgb: Int) -> Color {
            Color(red: Double(rgb >> 16) / 255, green: Double(rgb >> 8 & 255) / 255,
                  blue: Double(rgb & 255) / 255)
        }
        self.paper = color(paper)
        self.sidebar = color(sidebar)
        self.ink = color(ink)
    }

    var background: LinearGradient {
        gradient(over: paper)
    }

    var sidebarBackground: LinearGradient {
        gradient(over: sidebar)
    }

    private func gradient(over base: Color) -> LinearGradient {
        LinearGradient(colors: [base.mix(with: ink, by: 0.06), base],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

extension EnvironmentValues {
    @Entry var notebook = NotebookTheme.parchment.palette(for: .light)
}
