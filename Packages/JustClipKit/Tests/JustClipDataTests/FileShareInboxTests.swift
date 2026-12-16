import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import JustClipDomain
import Testing
@testable import JustClipData

@Suite("FileShareInbox")
struct FileShareInboxTests {
    let directory = FileManager.default.temporaryDirectory.appending(path: "FileShareInboxTests-\(UUID().uuidString)")

    @Test("Clips round-trip through files, oldest first, and can be removed")
    func clips() throws {
        let inbox = FileShareInbox(directory: directory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let older = SharedClip(text: "older", destination: .newPage, position: .top, createdAt: Date(timeIntervalSince1970: 1_000))
        let newer = SharedClip(text: "newer", destination: .page(UUID()), createdAt: Date(timeIntervalSince1970: 2_000))
        try inbox.add(newer)
        try inbox.add(older)

        #expect(try inbox.pending() == [older, newer])
        try inbox.remove(id: older.id)
        #expect(try inbox.pending() == [newer])
        try inbox.remove(id: older.id) // removing twice is fine
    }

    @Test("Pictures round-trip; clips saved before pictures existed still load")
    func images() throws {
        let inbox = FileShareInbox(directory: directory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let clip = SharedClip(
            text: "",
            images: [SharedImage(data: Data([0x89, 0x50, 0x4E, 0x47]), pixelWidth: 3, pixelHeight: 4)],
            destination: .newPage,
            createdAt: Date(timeIntervalSince1970: 1_000)
        )
        try inbox.add(clip)
        #expect(try inbox.pending() == [clip])

        let legacyID = UUID()
        let legacy = """
        {"id":"\(legacyID.uuidString)","text":"old","destination":{"newPage":{}},"position":"bottom","createdAt":"2026-01-01T00:00:00Z"}
        """
        try Data(legacy.utf8).write(to: inbox.inboxDirectory.appending(path: "\(legacyID.uuidString).json"))
        let loaded = try #require(try inbox.pending().first { $0.id == legacyID })
        #expect(loaded.text == "old")
        #expect(loaded.images.isEmpty)
    }

    @Test("Normalizing shrinks a big picture to 2048 px and keeps its shape")
    func normalize() throws {
        let png = try #require(Self.png(width: 4000, height: 1000))
        let result = try #require(ImageNormalizer.normalize(png))
        #expect(result.pixelWidth == 2048)
        #expect(result.pixelHeight == 512)
        #expect(ImageNormalizer.normalize(Data("not an image".utf8)) == nil)
    }

    private static func png(width: Int, height: Int) -> Data? {
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ), let image = context.makeImage() else { return nil }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? output as Data : nil
    }

    @Test("The page directory round-trips, and is empty before the app writes it")
    func pageDirectory() throws {
        let inbox = FileShareInbox(directory: directory)
        defer { try? FileManager.default.removeItem(at: directory) }
        #expect(try inbox.pageDirectory().isEmpty)
        let pages = [PageSummary(id: UUID(), title: "Groceries")]
        try inbox.savePageDirectory(pages)
        #expect(try inbox.pageDirectory() == pages)
    }
}

@Suite("FileWidgetPageStore")
struct FileWidgetPageStoreTests {
    @Test("Pages round-trip, and saving the same pages again reports no change")
    func roundTrip() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "WidgetStore-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = FileWidgetPageStore(directory: directory)
        #expect(store.load().isEmpty)

        let pages = [WidgetPage(page: Page(body: "Groceries\n- [ ] milk"))]
        #expect(try store.save(pages))
        #expect(store.load() == pages)
        #expect(try !store.save(pages))
    }
}
