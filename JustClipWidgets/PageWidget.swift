import AppIntents
import JustClipDomain
import SwiftUI
import WidgetKit

/// Small widget: one page, with its title in a shaded band over the page's colour.
/// Touch and hold → Edit Widget to choose the page; until then it shows the first pinned
/// page, or the latest edit when nothing is pinned.
struct PageWidget: Widget {
    // Stored in people's widget setups: don't change.
    let kind = "PageWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: PageWidgetIntent.self, provider: PageProvider()) { entry in
            PageWidgetView(entry: entry)
                .notebookTheme(entry.theme)
        }
        .configurationDisplayName("Page")
        .description("Keep a page on your Home Screen.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}

struct PageWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Page"
    static let description = IntentDescription("Choose the page to show.")

    @Parameter(title: "Page")
    var page: WidgetPageEntity?
}

/// A page to pick in Edit Widget. Its ID is the page's, the same on every device.
struct WidgetPageEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Page"
    static let defaultQuery = WidgetPageQuery()

    let id: UUID
    let title: String
    let preview: String

    init(page: WidgetPage) {
        id = page.id
        title = page.title
        preview = page.preview
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)", subtitle: preview.isEmpty ? nil : "\(preview)")
    }
}

struct WidgetPageQuery: EntityStringQuery {
    func entities(for identifiers: [UUID]) async throws -> [WidgetPageEntity] {
        let wanted = Set(identifiers)
        return WidgetData.pages().filter { wanted.contains($0.id) }.map(WidgetPageEntity.init(page:))
    }

    func entities(matching string: String) async throws -> [WidgetPageEntity] {
        WidgetData.pages()
            .filter { page in
                page.title.localizedStandardContains(string)
                    || page.lines.contains { $0.text.localizedStandardContains(string) }
            }
            .map(WidgetPageEntity.init(page:))
    }

    /// Pinned pages first, then the most recently edited (see `WidgetPages.snapshot`).
    func suggestedEntities() async throws -> [WidgetPageEntity] {
        WidgetData.pages().map(WidgetPageEntity.init(page:))
    }
}

struct PageEntry: TimelineEntry {
    enum Content {
        case page(WidgetPage)
        /// The chosen page was deleted.
        case missing
        /// There are no pages yet.
        case empty
    }

    let date: Date
    let content: Content
    let theme: NotebookTheme
}

struct PageProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> PageEntry {
        PageEntry(date: .now, content: .page(WidgetData.samples[0]), theme: .automatic)
    }

    func snapshot(for configuration: PageWidgetIntent, in context: Context) async -> PageEntry {
        if context.isPreview, WidgetData.pages().isEmpty { return placeholder(in: context) }
        return entry(for: configuration)
    }

    /// One entry: the app reloads widgets whenever pages change.
    func timeline(for configuration: PageWidgetIntent, in context: Context) async -> Timeline<PageEntry> {
        Timeline(entries: [entry(for: configuration)], policy: .never)
    }

    private func entry(for configuration: PageWidgetIntent) -> PageEntry {
        let pages = WidgetData.pages()
        let content: PageEntry.Content
        if let chosen = configuration.page {
            content = pages.first { $0.id == chosen.id }.map(PageEntry.Content.page) ?? .missing
        } else {
            content = pages.first.map(PageEntry.Content.page) ?? .empty
        }
        return PageEntry(date: .now, content: content, theme: WidgetData.theme())
    }
}

struct PageWidgetView: View {
    @Environment(\.notebook) private var notebook
    let entry: PageEntry

    var body: some View {
        switch entry.content {
        case .page(let page):
            pageView(page)
        case .missing:
            message("This page was deleted.", detail: "Touch and hold to choose another.", link: nil)
        case .empty:
            message("No pages yet", detail: "Tap to start one.", link: AppLink.newPage.url)
        }
    }

    private func pageView(_ page: WidgetPage) -> some View {
        let tint = PageTint(palette: notebook, color: page.color)
        return VStack(alignment: .leading, spacing: 0) {
            Text(page.title)
                .font(.system(.subheadline, design: .serif).weight(.semibold))
                .foregroundStyle(notebook.ink)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.top, 14)
                .padding(.bottom, 8)
                .background(tint.band)
                .widgetAccentable()

            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(page.lines.prefix(6).enumerated()), id: \.offset) { _, line in
                    PageLineView(line: line, accent: tint.accent)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)

            Spacer(minLength: 0)
        }
        .containerBackground(for: .widget) { tint.fill }
        .widgetURL(AppLink.page(page.id).url)
    }

    private func message(_ title: LocalizedStringKey, detail: LocalizedStringKey, link: URL?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(.subheadline, design: .serif).weight(.semibold))
            Text(detail)
                .font(.caption)
                .foregroundStyle(notebook.ink.opacity(0.7))
            Spacer(minLength: 0)
        }
        .foregroundStyle(notebook.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .containerBackground(for: .widget) { notebook.background }
        .widgetURL(link)
    }
}

#Preview(as: .systemSmall) {
    PageWidget()
} timeline: {
    PageEntry(date: .now, content: .page(WidgetData.samples[0]), theme: .parchment)
    PageEntry(date: .now, content: .page(WidgetData.samples[1]), theme: .midnight)
    PageEntry(date: .now, content: .missing, theme: .sage)
}
