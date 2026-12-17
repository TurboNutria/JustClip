import AppIntents
import JustClipDomain

// The type names below are stored in people's saved shortcuts: don't rename them.

/// "Add to ScratchClip": adds text to a page without opening the app, from Shortcuts,
/// Siri, Spotlight or the Action button. With no page chosen, it starts a new one.
struct AddToJustClipIntent: AppIntent {
    static let title: LocalizedStringResource = "Add to ScratchClip"
    static let description = IntentDescription(
        "Adds text to the bottom or top of a page. Leave Page empty to start a new page with it.",
        categoryName: "Pages"
    )
    static let supportedModes: IntentModes = .background

    @Parameter(title: "Text", inputOptions: String.IntentInputOptions(multiline: true))
    var text: String

    @Parameter(title: "Page", description: "Leave empty to start a new page.")
    var page: PageEntity?

    @Parameter(title: "Position", default: .bottom)
    var position: ClipPlacement

    static var parameterSummary: some ParameterSummary {
        Summary("Add \(\.$text) to \(\.$page)") {
            \.$position
        }
    }

    @Dependency private var dependencies: AppDependencies

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<PageEntity> & ProvidesDialog {
        // Ask before saving anything: a value request runs perform() again from the top.
        guard !text.allSatisfy(\.isWhitespace) else {
            throw $text.needsValueError("What do you want to add?")
        }
        guard let saved = try ClipAdding.add(
            text,
            toPage: page?.id,
            at: position.clipPosition,
            repository: dependencies.repository
        ) else {
            throw $text.needsValueError("What do you want to add?")
        }
        return .result(value: PageEntity(page: saved), dialog: "Added to \(saved.title).")
    }
}

/// "Open Page": shows a page in ScratchClip. Also what runs when a page is tapped in Spotlight.
struct OpenPageIntent: OpenIntent {
    static let title: LocalizedStringResource = "Open Page"
    static let description = IntentDescription("Opens a page in ScratchClip.", categoryName: "Pages")
    static let supportedModes: IntentModes = .foreground

    @Parameter(title: "Page")
    var target: PageEntity

    @Dependency private var dependencies: AppDependencies

    @MainActor
    func perform() async throws -> some IntentResult {
        dependencies.show(pageID: target.id)
        return .result()
    }
}

/// "New Page": opens ScratchClip on a blank page, ready to type. A good fit for the Action button.
struct NewPageIntent: AppIntent {
    static let title: LocalizedStringResource = "New Page"
    static let description = IntentDescription("Opens ScratchClip on a new, empty page.", categoryName: "Pages")
    static let supportedModes: IntentModes = .foreground

    @Dependency private var dependencies: AppDependencies

    @MainActor
    func perform() async throws -> some IntentResult {
        dependencies.startNewPage()
        return .result()
    }
}

/// Where "Add to ScratchClip" puts the text. Raw values are stored in saved shortcuts:
/// never change them, only add.
enum ClipPlacement: String, AppEnum {
    case top
    case bottom

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Position"
    static let caseDisplayRepresentations: [ClipPlacement: DisplayRepresentation] = [
        .top: DisplayRepresentation(title: "Top", subtitle: "Just below the title"),
        .bottom: DisplayRepresentation(title: "Bottom"),
    ]

    var clipPosition: ClipPosition {
        switch self {
        case .top: .top
        case .bottom: .bottom
        }
    }
}

/// Ready-made shortcuts: they work in Siri, Spotlight and the Shortcuts app (and can
/// go on the Action button) without any setup. Phrases are what people say to Siri:
/// add new ones freely, but don't reword or remove shipped ones.
struct JustClipShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddToJustClipIntent(),
            phrases: [
                "Add to \(.applicationName)",
                "Clip to \(.applicationName)",
                "Add to \(\.$page) in \(.applicationName)",
            ],
            shortTitle: "Add to ScratchClip",
            systemImageName: "text.badge.plus"
        )
        AppShortcut(
            intent: NewPageIntent(),
            phrases: [
                "New page in \(.applicationName)",
                "Start a \(.applicationName) page",
            ],
            shortTitle: "New Page",
            systemImageName: "square.and.pencil"
        )
        AppShortcut(
            intent: OpenPageIntent(),
            phrases: [
                "Open \(\.$target) in \(.applicationName)",
                "Open a page in \(.applicationName)",
            ],
            shortTitle: "Open Page",
            systemImageName: "doc.text"
        )
    }

    static let shortcutTileColor: ShortcutTileColor = .orange
}
