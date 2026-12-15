import Foundation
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
