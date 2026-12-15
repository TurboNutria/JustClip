import Foundation
import JustClipData
import JustClipDomain
import JustClipPresentation
import LinkPresentation
import SwiftUI

/// Reads what another app shared into clip text. Used by the iOS and Mac share sheets.
@MainActor
enum SharedItems {
    /// Text and/or a web link from the share sheet, as clip text.
    static func clipText(from context: NSExtensionContext?) async -> String {
        let items = context?.inputItems.compactMap { $0 as? NSExtensionItem } ?? []
        var text: String?
        var url: URL?
        var title: String?

        for item in items {
            if title == nil, let content = item.attributedContentText?.string, !content.isEmpty {
                title = content
            }
            for provider in item.attachments ?? [] {
                if url == nil, let loaded = await load(NSURL.self, from: provider) {
                    url = loaded as URL
                } else if text == nil, let loaded = await load(NSString.self, from: provider) {
                    text = loaded as String
                }
            }
        }
        // A file URL isn't a web link; keep only web addresses.
        if let scheme = url?.scheme, !["http", "https"].contains(scheme) { url = nil }
        // Some apps share a bare link (no title, no text): ask the page for its title,
        // so the clip reads "[Product name](…)" instead of a raw URL.
        if let url, (title ?? "").isEmpty, (text ?? "").isEmpty {
            title = await fetchTitle(for: url)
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

/// Builds the share sheet's content for either platform.
@MainActor
enum ShareSheet {
    private static let lastPageKey = "share.lastPageID"

    static func content(
        for context: NSExtensionContext?,
        onCancel: @escaping () -> Void,
        onFinish: @escaping () -> Void
    ) -> AnyView {
        guard let inbox = FileShareInbox.appGroup() else {
            return AnyView(ShareUnavailableView(onClose: onCancel))
        }
        let defaults = UserDefaults(suiteName: FileShareInbox.appGroupID)
        let lastPageID = defaults?.string(forKey: lastPageKey).flatMap(UUID.init(uuidString:))
        let viewModel = ShareViewModel(text: "", inbox: inbox, lastPageID: lastPageID)
        // The sheet shows right away; the clip fills in once the shared items have loaded,
        // so a slow (or failed) load never leaves an empty sheet.
        Task {
            let text = await SharedItems.clipText(from: context)
            if viewModel.text.isEmpty { viewModel.text = text }
        }
        return AnyView(ShareView(
            viewModel: viewModel,
            onCancel: onCancel,
            onAdded: {
                defaults?.set(viewModel.chosenPageID?.uuidString, forKey: lastPageKey)
                onFinish()
            }
        ))
    }
}
