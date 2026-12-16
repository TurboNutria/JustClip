import AppIntents
import CoreSpotlight
import JustClipDomain

/// A page as Shortcuts, Siri and Spotlight see it.
///
/// Its `id` is the page's UUID, which is the same on every device (pages sync through
/// iCloud), so a saved shortcut keeps pointing at the same page. Don't change it.
struct PageEntity: IndexedEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: "Page",
        numericFormat: "\(placeholder: .int) pages"
    )
    static let defaultQuery = PageQuery()

    let id: UUID

    @Property(title: "Title", indexingKey: \.title)
    var title: String

    /// The page as it reads (no markdown), plus link addresses, so Spotlight finds
    /// pages by anything in them.
    @Property(title: "Text", indexingKey: \.textContent)
    var text: String

    @Property(title: "Last Edited", indexingKey: \.contentModificationDate)
    var modifiedAt: Date

    /// The line under the title in pickers and Spotlight.
    private let preview: String

    init(page: Page) {
        id = page.id
        preview = PageTitle.preview(from: page.body)
        title = page.title
        text = PageSearch.searchableText(of: page.body)
        modifiedAt = page.modifiedAt
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(title)",
            subtitle: preview.isEmpty ? nil : "\(preview)",
            image: DisplayRepresentation.Image(systemName: "doc.text")
        )
    }
}

/// Finds pages for Shortcuts and Siri: by ID (saved shortcuts), by name (typing in the
/// picker), and the recent pages the picker suggests.
struct PageQuery: EntityStringQuery {
    @Dependency private var dependencies: AppDependencies

    @MainActor
    func entities(for identifiers: [PageEntity.ID]) async throws -> [PageEntity] {
        let wanted = Set(identifiers)
        return try dependencies.repository.pages()
            .filter { wanted.contains($0.id) }
            .map(PageEntity.init(page:))
    }

    /// The same matching as the sidebar search.
    @MainActor
    func entities(matching string: String) async throws -> [PageEntity] {
        PageSearch.results(for: string, in: try dependencies.repository.pages())
            .map { PageEntity(page: $0.page) }
    }

    /// Most recently edited first, like the pages people are likely to want.
    @MainActor
    func suggestedEntities() async throws -> [PageEntity] {
        try dependencies.repository.pages()
            .filter { !$0.isBlank }
            .sorted { $0.modifiedAt > $1.modifiedAt }
            .map(PageEntity.init(page:))
    }
}
