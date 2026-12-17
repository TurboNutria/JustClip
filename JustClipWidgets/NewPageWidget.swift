import SwiftUI
import WidgetKit

/// Small widget: tap to open ScratchClip on a new, empty page.
struct NewPageWidget: Widget {
    // Stored in people's widget setups: don't change.
    let kind = "NewPageWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ThemeProvider()) { entry in
            NewPageWidgetView()
                .notebookTheme(entry.theme)
        }
        .configurationDisplayName("New Page")
        .description("Start a new page with one tap.")
        .supportedFamilies([.systemSmall])
    }
}

struct ThemeEntry: TimelineEntry {
    let date: Date
    let theme: NotebookTheme
}

struct ThemeProvider: TimelineProvider {
    func placeholder(in context: Context) -> ThemeEntry {
        ThemeEntry(date: .now, theme: .automatic)
    }

    func getSnapshot(in context: Context, completion: @escaping (ThemeEntry) -> Void) {
        completion(ThemeEntry(date: .now, theme: WidgetData.theme()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ThemeEntry>) -> Void) {
        completion(Timeline(entries: [ThemeEntry(date: .now, theme: WidgetData.theme())], policy: .never))
    }
}

struct NewPageWidgetView: View {
    @Environment(\.notebook) private var notebook

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "plus")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(notebook.paper)
                .frame(width: 64, height: 64)
                .background(notebook.ink, in: .circle)
                .widgetAccentable()
            Text("New Page")
                .font(.system(.subheadline, design: .serif).weight(.semibold))
                .foregroundStyle(notebook.ink)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .containerBackground(for: .widget) { notebook.background }
        .widgetURL(AppLink.newPage.url)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

#Preview(as: .systemSmall) {
    NewPageWidget()
} timeline: {
    ThemeEntry(date: .now, theme: .parchment)
    ThemeEntry(date: .now, theme: .dusk)
}
