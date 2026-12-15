import JustClipData
import JustClipDomain
import JustClipPresentation
import LinkPresentation
import SwiftUI
import UIKit

/// Entry point of the share extension: reads what was shared, then shows ``ShareView``.
///
/// The clip goes into the App Group inbox; the app adds it to the page the next time
/// it's opened or comes to the front (see `SharedClipImport`).
final class ShareViewController: UIViewController {
    private static let lastPageKey = "share.lastPageID"
    private let defaults = UserDefaults(suiteName: FileShareInbox.appGroupID)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        show()
    }

    /// Shows the sheet right away and fills in the clip once the shared items have loaded,
    /// so a slow (or failed) load never leaves an empty sheet.
    private func show() {
        let rootView: AnyView
        if let inbox = FileShareInbox.appGroup() {
            let lastPageID = defaults?.string(forKey: Self.lastPageKey).flatMap(UUID.init(uuidString:))
            let viewModel = ShareViewModel(text: "", inbox: inbox, lastPageID: lastPageID)
            Task {
                let text = await sharedText()
                // Don't overwrite anything the user already typed.
                if viewModel.text.isEmpty { viewModel.text = text }
            }
            rootView = AnyView(ShareView(
                viewModel: viewModel,
                onCancel: { [weak self] in self?.cancel() },
                onAdded: { [weak self] in
                    self?.defaults?.set(viewModel.chosenPageID?.uuidString, forKey: Self.lastPageKey)
                    self?.finish()
                }
            ))
        } else {
            rootView = AnyView(ShareUnavailableView { [weak self] in self?.cancel() })
        }

        let host = UIHostingController(rootView: rootView)
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }

    private func finish() {
        extensionContext?.completeRequest(returningItems: nil)
    }

    private func cancel() {
        extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
    }

    // MARK: - Reading the shared items

    /// Text and/or a web link from the share sheet, as clip text.
    private func sharedText() async -> String {
        let items = extensionContext?.inputItems.compactMap { $0 as? NSExtensionItem } ?? []
        var text: String?
        var url: URL?
        var title: String?

        for item in items {
            if title == nil, let content = item.attributedContentText?.string, !content.isEmpty {
                title = content
            }
            for provider in item.attachments ?? [] {
                if url == nil, let loaded = await Self.load(NSURL.self, from: provider) {
                    url = loaded as URL
                } else if text == nil, let loaded = await Self.load(NSString.self, from: provider) {
                    text = loaded as String
                }
            }
        }
        // A file URL isn't a web link; keep only web addresses.
        if let scheme = url?.scheme, !["http", "https"].contains(scheme) { url = nil }
        // Some apps share a bare link (no title, no text): ask the page for its title,
        // so the clip reads "[Product name](…)" instead of a raw URL.
        if let url, (title ?? "").isEmpty, (text ?? "").isEmpty {
            title = await Self.fetchTitle(for: url)
        }
        return SharedContent.clipText(text: text, url: url, title: title)
    }

    /// The web page's title, or nil if it can't be fetched within a few seconds.
    private static func fetchTitle(for url: URL) async -> String? {
        let provider = LPMetadataProvider()
        provider.timeout = 3
        return try? await provider.startFetchingMetadata(for: url).title
    }

    /// One typed object from a provider, or nil. (The untyped `loadItem` API hangs in
    /// share extensions on current systems.)
    private static func load<T: NSItemProviderReading & NSObject>(_ type: T.Type, from provider: NSItemProvider) async -> T? {
        guard provider.canLoadObject(ofClass: type) else { return nil }
        return await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: type) { object, _ in
                continuation.resume(returning: object as? T)
            }
        }
    }
}
