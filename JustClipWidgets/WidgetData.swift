import JustClipData
import JustClipDomain
import SwiftUI
import WidgetKit

/// What the widgets read: the pages the app left in the App Group, and the theme.
///
/// The readers are `nonisolated`: App Intents runs the page queries off the main
/// actor, and all they do is read a file and UserDefaults, which is safe anywhere.
enum WidgetData {
    nonisolated static func pages() -> [WidgetPage] {
        FileWidgetPageStore.appGroup()?.load() ?? []
    }

    /// The notebook theme picked in the app's Settings.
    nonisolated static func theme() -> NotebookTheme {
        UserDefaults(suiteName: FileShareInbox.appGroupID)?
            .string(forKey: NotebookTheme.sharedKey)
            .flatMap(NotebookTheme.init(rawValue:)) ?? .automatic
    }

    /// Shown in the widget gallery and while a widget loads.
    static let samples: [WidgetPage] = [
        WidgetPage(id: UUID(), title: "Groceries", lines: [
            .init(kind: .checkbox(isChecked: true), text: "Oat milk"),
            .init(kind: .checkbox(isChecked: false), text: "Coffee beans"),
            .init(kind: .checkbox(isChecked: false), text: "Sourdough"),
            .init(kind: .checkbox(isChecked: false), text: "Lemons"),
        ], color: .green, modifiedAt: .now),
        WidgetPage(id: UUID(), title: "Trip ideas", lines: [
            .init(kind: .text, text: "Lisbon in spring, then the coast"),
        ], color: .orange, modifiedAt: .now),
        WidgetPage(id: UUID(), title: "Reading list", lines: [
            .init(kind: .bullet, text: "The Overstory"),
        ], color: .blue, modifiedAt: .now),
        WidgetPage(id: UUID(), title: "Gift ideas", lines: [
            .init(kind: .text, text: "Something for Sam's birthday"),
        ], color: .purple, modifiedAt: .now),
        WidgetPage(id: UUID(), title: "Podcast notes", lines: [
            .init(kind: .quote, text: "Make it work, then make it nice"),
        ], color: .pink, modifiedAt: .now),
        WidgetPage(id: UUID(), title: "Recipes", lines: [
            .init(kind: .text, text: "Lentil soup with lemon"),
        ], color: .teal, modifiedAt: .now),
    ]
}

/// Colours for one page on the notebook paper: the page's own tint, and a deeper
/// shade for its title band (see the page widget).
struct PageTint {
    let palette: NotebookPalette
    let color: PageColor

    var fill: Color { palette.paper.mix(with: color.color, by: 0.22) }
    var band: Color { palette.paper.mix(with: color.color, by: 0.42) }
    var accent: Color { color.color }
}

/// The notebook palette for the theme and the current light/dark appearance.
struct ThemedPalette: ViewModifier {
    let theme: NotebookTheme
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content.environment(\.notebook, theme.palette(for: theme.scheme ?? scheme))
    }
}

extension View {
    func notebookTheme(_ theme: NotebookTheme) -> some View {
        modifier(ThemedPalette(theme: theme))
    }
}

/// One line of a page, as the page widget shows it.
struct PageLineView: View {
    @Environment(\.notebook) private var notebook
    let line: WidgetPage.Line
    let accent: Color

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            switch line.kind {
            case .checkbox(let isChecked):
                Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(accent)
                    .widgetAccentable()
                Text(line.text)
                    .strikethrough(isChecked)
                    .foregroundStyle(notebook.ink.opacity(isChecked ? 0.55 : 1))
            case .bullet:
                Text(verbatim: "•").foregroundStyle(accent)
                Text(line.text)
            case .heading:
                Text(line.text).fontWeight(.semibold)
            case .quote:
                Text(line.text).italic().foregroundStyle(notebook.ink.opacity(0.75))
            case .attachment:
                Label(line.text, systemImage: line.text == "Drawing" ? "scribble" : "photo")
                    .foregroundStyle(notebook.ink.opacity(0.6))
            case .text:
                Text(line.text)
            }
        }
        .font(.caption)
        .foregroundStyle(notebook.ink)
        .lineLimit(1)
    }
}

/// The round + from the app's sidebar, as a link that opens a new page.
struct NewPageLink: View {
    @Environment(\.notebook) private var notebook
    var size: CGFloat = 36

    var body: some View {
        Link(destination: AppLink.newPage.url) {
            Image(systemName: "plus")
                .font(.system(size: size * 0.45, weight: .semibold))
                .foregroundStyle(notebook.paper)
                .frame(width: size, height: size)
                .background(notebook.ink, in: .circle)
                .widgetAccentable()
        }
        .accessibilityLabel("New Page")
    }
}
