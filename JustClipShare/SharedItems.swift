import Foundation
import JustClipData
import JustClipDomain
import JustClipPresentation
import LinkPresentation
import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import UIKit
private typealias PlatformImage = UIImage
#else
import AppKit
private typealias PlatformImage = NSImage
#endif

/// Reads what another app shared into clip text and pictures. Used by the iOS and Mac
/// share sheets.
@MainActor
enum SharedItems {
    /// The most pictures one share takes (matches the Info.plist activation rule).
    static let maxImages = 10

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
            // Pictures are read by `images(from:)`. (A photo can also offer its file URL,
            // which would otherwise take the place of a web link.)
            for provider in item.attachments ?? [] where !isImage(provider) {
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

    /// True if any shared item is a picture, so the sheet can show it's loading them.
    static func hasImages(in context: NSExtensionContext?) -> Bool {
        providers(in: context).contains(where: isImage)
    }

    /// Shared pictures, resized and encoded for storage, in the order they were shared.
    /// One that can't be read is skipped.
    static func images(from context: NSExtensionContext?) async -> [SharedImage] {
        var images: [SharedImage] = []
        for provider in providers(in: context) {
            guard images.count < maxImages else { break }
            guard let data = await imageData(from: provider) else { continue }
            // Off the main thread: resizing a big photo takes a moment.
            let normalized = await Task.detached(priority: .userInitiated) {
                ImageNormalizer.normalize(data)
            }.value
            if let normalized {
                images.append(SharedImage(data: normalized.data, pixelWidth: normalized.pixelWidth, pixelHeight: normalized.pixelHeight))
            }
        }
        return images
    }

    private static func providers(in context: NSExtensionContext?) -> [NSItemProvider] {
        let items = context?.inputItems.compactMap { $0 as? NSExtensionItem } ?? []
        return items.flatMap { $0.attachments ?? [] }
    }

    private static func isImage(_ provider: NSItemProvider) -> Bool {
        provider.hasItemConformingToTypeIdentifier(UTType.image.identifier)
            || provider.canLoadObject(ofClass: PlatformImage.self)
    }

    /// The picture's file data, or (for an image that only exists in memory, like a
    /// marked-up screenshot) the image object encoded as PNG/TIFF.
    private static func imageData(from provider: NSItemProvider) async -> Data? {
        guard isImage(provider) else { return nil }
        if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            let data: Data? = await withCheckedContinuation { continuation in
                _ = provider.loadDataRepresentation(for: .image) { data, _ in
                    continuation.resume(returning: data)
                }
            }
            if let data { return data }
        }
        guard let image = await load(PlatformImage.self, from: provider) else { return nil }
        #if os(iOS)
        return image.pngData()
        #else
        return image.tiffRepresentation
        #endif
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
        viewModel.isLoadingImages = SharedItems.hasImages(in: context)
        Task {
            let text = await SharedItems.clipText(from: context)
            if viewModel.text.isEmpty { viewModel.text = text }
            if viewModel.isLoadingImages {
                viewModel.images = await SharedItems.images(from: context)
                viewModel.isLoadingImages = false
            }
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
