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

@MainActor
@Suite("DrawingCopies: copying")
struct DrawingCopiesAdoptionTests {
    @Test("Borrowed drawings are copied into the page and the body points at the copies")
    func copiesBorrowed() throws {
        let owner = Page(body: "Owner")
        let target = Page(body: "Target")
        let repository = InMemoryPageRepository(pages: [owner, target])
        let original = Drawing(pageID: owner.id, strokeData: Data([3]), height: 300)
        try repository.save(original)

        let body = "Target\n" + DrawingReference.markdown(for: original.id)
        let adoption = try DrawingCopies.copyBorrowedDrawings(in: body, pageID: target.id, repository: repository)

        let copy = try #require(adoption.copies.first)
        #expect(adoption.body == "Target\n" + DrawingReference.markdown(for: copy.id))
        #expect(try repository.drawing(id: copy.id)?.pageID == target.id)
        #expect(try repository.drawing(id: copy.id)?.strokeData == Data([3]))
        #expect(try repository.drawing(id: copy.id)?.height == 300)
        #expect(try repository.drawing(id: original.id)?.pageID == owner.id)
    }

    @Test("Nothing to copy leaves the body unchanged")
    func nothingToCopy() throws {
        let page = Page(body: "Plain")
        let repository = InMemoryPageRepository(pages: [page])
        let adoption = try DrawingCopies.copyBorrowedDrawings(in: "Plain", pageID: page.id, repository: repository)
        #expect(adoption.body == "Plain")
        #expect(adoption.copies.isEmpty)
    }
}
