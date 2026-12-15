import Foundation
import Testing
@testable import JustClipDomain

@Suite("Images in pages")
struct ImageTests {
    @Test("Image lines parse as one whole-line token and don't show as text")
    func parsing() throws {
        let id = UUID()
        let body = "Sketch\n" + ImageReference.markdown(for: id)
        let token = try #require(MarkdownParser.parse(body).last)
        #expect(token.kind == .image(id: id))
        #expect(ImageReference.imageIDs(in: body) == [id])
        #expect(Page(body: ImageReference.markdown(for: id) + "\nCaption").title == "Caption")
    }

    @Test("The cursor jumps over an image line, like a drawing")
    func cursor() {
        let reference = ImageReference.markdown(for: UUID())
        let text = "a\n" + reference + "\nb"
        let start = 2
        let end = start + reference.utf16.count
        let snapped = MarkdownEditing.snappedSelection(NSRange(location: start, length: 0), previous: NSRange(location: 1, length: 0), in: text)
        #expect(snapped == NSRange(location: end + 1, length: 0))
    }

    @Test("VoiceOver, list rows and export know about images")
    func describedEverywhere() {
        let image = PageImage(pageID: UUID(), data: Data([0x89, 0x50, 0x4E, 0x47, 1]), pixelWidth: 10, pixelHeight: 10)
        let body = "Photos\n" + ImageReference.markdown(for: image.id)
        let labels = MarkdownSpeech.Labels(checked: "checked", unchecked: "unchecked", drawing: "Drawing", image: "Image")
        #expect(MarkdownSpeech.spokenText(of: body, labels: labels) == "Photos\nImage")
        #expect(PageOverview.of(body).kind == .image(id: image.id))
        #expect(PageExport.plain.contents(text: body, title: "Photos").contains("[Image]"))
        #expect(PageExport.html.contents(text: body, title: "Photos", images: [image.id: image]).contains("data:image/png;base64,"))
    }

    @Test("Display height keeps the aspect ratio, caps tall images, and doesn't upscale")
    func displayHeight() {
        let wide = PageImage(pageID: UUID(), data: Data(), pixelWidth: 2000, pixelHeight: 1000)
        #expect(wide.displayHeight(forWidth: 500) == 250)
        let tall = PageImage(pageID: UUID(), data: Data(), pixelWidth: 1000, pixelHeight: 4000)
        #expect(tall.displayHeight(forWidth: 500) == 420)
        let small = PageImage(pageID: UUID(), data: Data(), pixelWidth: 200, pixelHeight: 100)
        #expect(small.displayHeight(forWidth: 500) == 50)
    }

    @Test("Unreferenced images are cleaned up with the same rules as drawings")
    @MainActor
    func cleanup() throws {
        let longAgo = Date(timeIntervalSinceNow: -DrawingCleanup.gracePeriod - 60)
        let page = Page(body: "No images left", modifiedAt: longAgo)
        let repository = InMemoryPageRepository(pages: [page])
        let orphan = PageImage(pageID: page.id, data: Data([1]), pixelWidth: 1, pixelHeight: 1, modifiedAt: longAgo)
        try repository.save(orphan)
        #expect(try DrawingCleanup.run(using: repository) == 1)
        #expect(try repository.image(id: orphan.id) == nil)
    }
}
