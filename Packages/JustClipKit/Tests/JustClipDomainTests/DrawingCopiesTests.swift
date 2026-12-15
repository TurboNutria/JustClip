import Foundation
import Testing
@testable import JustClipDomain

@Suite("DrawingCopies")
struct DrawingCopiesTests {
    let pageID = UUID()
    let otherPageID = UUID()

    private func line(_ id: UUID) -> String { DrawingReference.markdown(for: id) }

    @Test("A drawing used once in its own page needs no copy")
    func ownAndUnique() {
        let id = UUID()
        let body = "Notes\n" + line(id) + "\nmore"
        #expect(DrawingCopies.needingCopy(in: body, pageID: pageID) { _ in pageID }.isEmpty)
    }

    @Test("Pasting a drawing line twice copies the second one")
    func repeatInSamePage() {
        let id = UUID()
        let body = line(id) + "\ntext\n" + line(id)
        let needing = DrawingCopies.needingCopy(in: body, pageID: pageID) { _ in pageID }
        #expect(needing.count == 1)
        #expect(needing.first?.range.location == (line(id) + "\ntext\n").utf16.count)
    }

    @Test("A drawing from another page is copied")
    func fromAnotherPage() {
        let id = UUID()
        let needing = DrawingCopies.needingCopy(in: "Pasted\n" + line(id), pageID: pageID) { _ in otherPageID }
        #expect(needing.map(\.id) == [id])
    }

    @Test("Drawings that aren't stored (missing or not synced yet) are left alone")
    func unknownDrawing() {
        let id = UUID()
        #expect(DrawingCopies.needingCopy(in: line(id) + "\n" + line(id), pageID: pageID) { _ in nil }.isEmpty)
    }

    @Test("Replacing keeps the text length, so the cursor stays put")
    func replacingKeepsLength() throws {
        let id = UUID()
        let body = "a\n" + line(id) + "\nb"
        let occurrence = try #require(DrawingCopies.occurrences(in: body).first)
        let newID = UUID()
        let updated = DrawingCopies.replacing(occurrence, with: newID, in: body)
        #expect(updated == "a\n" + line(newID) + "\nb")
        #expect(updated.utf16.count == body.utf16.count)
    }
}
