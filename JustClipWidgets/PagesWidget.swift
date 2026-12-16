import JustClipDomain
import SwiftUI
import WidgetKit

/// Medium, large and extra large: the most recently edited pages. Medium shows three;
/// large and extra large show as many as fit, with the + for a new page at the bottom.
struct PagesWidget: Widget {
    // Stored in people's widget setups: don't change.
    let kind = "PagesWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PagesProvider()) { entry in
            PagesWidgetView(entry: entry)
                .notebookTheme(entry.theme)
        }
        .configurationDisplayName("Pages")
        .description("Your latest pages, a tap away.")
        .supportedFamilies([.systemMedium, .systemLarge, .systemExtraLarge])
    }
}

struct PagesEntry: TimelineEntry {
    let date: Date
    let pages: [WidgetPage]
    let theme: NotebookTheme
}

struct PagesProvider: TimelineProvider {
    func placeholder(in context: Context) -> PagesEntry {
        PagesEntry(date: .now, pages: WidgetData.samples, theme: .automatic)
    }

    func getSnapshot(in context: Context, completion: @escaping (PagesEntry) -> Void) {
        let pages = WidgetData.pages()
        if context.isPreview, pages.isEmpty {
            completion(placeholder(in: context))
        } else {
            completion(PagesEntry(date: .now, pages: pages, theme: WidgetData.theme()))
        }
    }

    /// One entry: the app reloads widgets whenever pages change.
    func getTimeline(in context: Context, completion: @escaping (Timeline<PagesEntry>) -> Void) {
        let entry = PagesEntry(date: .now, pages: WidgetData.pages(), theme: WidgetData.theme())
        completion(Timeline(entries: [entry], policy: .never))
    }
}

struct PagesWidgetView: View {
    @Environment(\.notebook) private var notebook
    @Environment(\.widgetFamily) private var family
    let entry: PagesEntry

    private let rowHeight: CGFloat = 40
    private let spacing: CGFloat = 6
    private let buttonSize: CGFloat = 34

    private var showsNewPageButton: Bool { family != .systemMedium }
    /// Extra large is twice as wide: two columns.
    private var columns: Int { family == .systemExtraLarge ? 2 : 1 }

    var body: some View {
        GeometryReader { proxy in
            let pages = Array(entry.pages.prefix(capacity(for: proxy.size.height)))
            VStack(spacing: spacing) {
                if entry.pages.isEmpty {
                    empty
                } else {
                    LazyVGrid(
                        columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: columns),
                        spacing: spacing
                    ) {
                        ForEach(pages) { page in
                            PageRowLink(page: page, height: rowHeight)
                        }
                    }
                    Spacer(minLength: 0)
                }
                if showsNewPageButton {
                    NewPageLink(size: buttonSize)
                }
            }
        }
        .containerBackground(for: .widget) { notebook.background }
    }

    /// How many rows fit: three on medium, as many as the height allows otherwise.
    private func capacity(for height: CGFloat) -> Int {
        if family == .systemMedium { return 3 }
        let available = height - buttonSize - spacing
        let rows = max(Int((available + spacing) / (rowHeight + spacing)), 1)
        return rows * columns
    }

    private var empty: some View {
        VStack(spacing: 4) {
            Text("No pages yet")
                .font(.system(.subheadline, design: .serif).weight(.semibold))
            if !showsNewPageButton {
                Link("Start one", destination: AppLink.newPage.url)
                    .font(.caption)
            }
        }
        .foregroundStyle(notebook.ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A page in the list: a stripe of its colour, the title and its first line.
struct PageRowLink: View {
    @Environment(\.notebook) private var notebook
    let page: WidgetPage
    let height: CGFloat

    var body: some View {
        let tint = PageTint(palette: notebook, color: page.color)
        Link(destination: AppLink.page(page.id).url) {
            HStack(spacing: 10) {
                Capsule()
                    .fill(tint.accent)
                    .frame(width: 4)
                    .padding(.vertical, 6)
                    .widgetAccentable()
                VStack(alignment: .leading, spacing: 1) {
                    Text(page.title)
                        .font(.system(.subheadline, design: .serif).weight(.semibold))
                    if !page.preview.isEmpty {
                        Text(page.preview)
                            .font(.caption)
                            .foregroundStyle(notebook.ink.opacity(0.7))
                    }
                }
                .foregroundStyle(notebook.ink)
                .lineLimit(1)
                Spacer(minLength: 0)
                if page.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.caption2)
                        .foregroundStyle(tint.accent)
                        .widgetAccentable()
                        .accessibilityLabel("Pinned")
                }
            }
            .padding(.leading, 6)
            .padding(.trailing, 10)
            .frame(height: height)
            .background(tint.fill, in: .rect(cornerRadius: 10))
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview(as: .systemMedium) {
    PagesWidget()
} timeline: {
    PagesEntry(date: .now, pages: WidgetData.samples, theme: .parchment)
}

#Preview(as: .systemLarge) {
    PagesWidget()
} timeline: {
    PagesEntry(date: .now, pages: WidgetData.samples + WidgetData.samples, theme: .midnight)
}
