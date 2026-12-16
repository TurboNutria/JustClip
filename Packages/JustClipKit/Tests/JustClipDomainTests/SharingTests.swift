import Foundation
import Testing
@testable import JustClipDomain

@Suite("SharedContent")
struct SharedContentTests {
    let url = URL(string: "https://example.com/post")!

    @Test("A link with a title becomes a markdown link")
    func linkWithTitle() {
        #expect(SharedContent.clipText(text: nil, url: url, title: "A post") == "[A post](https://example.com/post)")
    }

    @Test("A bare link stays a URL")
    func bareLink() {
        #expect(SharedContent.clipText(text: nil, url: url, title: nil) == "https://example.com/post")
    }

    @Test("Safari's shared text is the page title: it isn't repeated")
    func textIsTitle() {
        #expect(SharedContent.clipText(text: "A post", url: url, title: "A post") == "[A post](https://example.com/post)")
    }

    @Test("Selected text is kept above the link")
    func selectionAndLink() {
        #expect(SharedContent.clipText(text: "a quote", url: url, title: "A post") == "a quote\n[A post](https://example.com/post)")
    }

    @Test("Text that already contains the URL is kept as is")
    func textWithURL() {
        let text = "Read this https://example.com/post"
        #expect(SharedContent.clipText(text: text, url: url, title: nil) == text)
    }

    @Test("Plain text is trimmed; brackets in titles don't break the link")
    func plainAndBrackets() {
        #expect(SharedContent.clipText(text: "  hello \n", url: nil, title: nil) == "hello")
        #expect(SharedContent.clipText(text: nil, url: url, title: "[Draft] Post") == "[(Draft) Post](https://example.com/post)")
    }
}

@MainActor
@Suite("SharedClipImport")
struct SharedClipImportTests {
    @Test("Clips are added to their page, oldest first, and leave the inbox")
    func importsIntoPage() throws {
        let page = Page(body: "Inbox\nfirst", sortKey: 1)
        let repository = InMemoryPageRepository(pages: [page])
        let inbox = InMemoryShareInbox()
        try inbox.add(SharedClip(text: "third", destination: .page(page.id), createdAt: .distantPast.addingTimeInterval(2)))
        try inbox.add(SharedClip(text: "second", destination: .page(page.id), createdAt: .distantPast.addingTimeInterval(1)))

        #expect(try SharedClipImport.run(inbox: inbox, repository: repository) == 2)
        #expect(try repository.page(id: page.id)?.body == "Inbox\nfirst\nsecond\nthird")
        #expect(try inbox.pending().isEmpty)
    }

    @Test("A clip for a new page, or a deleted page, becomes a new page")
    func newPages() throws {
        let repository = InMemoryPageRepository(pages: [Page(body: "Existing", sortKey: 1024)])
        let inbox = InMemoryShareInbox()
        try inbox.add(SharedClip(text: "Fresh idea", destination: .newPage, createdAt: .distantPast))
        try inbox.add(SharedClip(text: "Orphan", destination: .page(UUID()), createdAt: .distantPast.addingTimeInterval(1)))

        try SharedClipImport.run(inbox: inbox, repository: repository)
        #expect(try repository.pages().map(\.title) == ["Existing", "Fresh idea", "Orphan"])
    }

    @Test("Top keeps the page title in place")
    func top() throws {
        let page = Page(body: "Reading list\nold")
        let repository = InMemoryPageRepository(pages: [page])
        let inbox = InMemoryShareInbox()
        try inbox.add(SharedClip(text: "new", destination: .page(page.id), position: .top))
        try SharedClipImport.run(inbox: inbox, repository: repository)
        #expect(try repository.page(id: page.id)?.body == "Reading list\nnew\nold")
    }

    @Test("Shared pictures are stored on the page, as image lines after the text")
    func images() throws {
        let page = Page(body: "Screenshots")
        let repository = InMemoryPageRepository(pages: [page])
        let inbox = InMemoryShareInbox()
        let picture = SharedImage(data: Data([0xFF, 0xD8]), pixelWidth: 1200, pixelHeight: 800)
        try inbox.add(SharedClip(text: "The bug", images: [picture], destination: .page(page.id)))

        #expect(try SharedClipImport.run(inbox: inbox, repository: repository) == 1)
        #expect(try repository.page(id: page.id)?.body == "Screenshots\nThe bug\n\(ImageReference.markdown(for: picture.id))")
        let stored = try #require(try repository.image(id: picture.id))
        #expect(stored.pageID == page.id)
        #expect(stored.data == picture.data)
        #expect(stored.pixelWidth == 1200 && stored.pixelHeight == 800)
        #expect(try inbox.pending().isEmpty)
    }

    @Test("A clip of only pictures makes an untitled new page")
    func imagesOnly() throws {
        let repository = InMemoryPageRepository()
        let inbox = InMemoryShareInbox()
        let pictures = [SharedImage(data: Data([1]), pixelWidth: 10, pixelHeight: 10),
                        SharedImage(data: Data([2]), pixelWidth: 10, pixelHeight: 10)]
        try inbox.add(SharedClip(text: "  ", images: pictures, destination: .newPage))

        try SharedClipImport.run(inbox: inbox, repository: repository)
        let page = try #require(try repository.pages().first)
        #expect(page.title == PageTitle.placeholder)
        #expect(ImageReference.imageIDs(in: page.body) == pictures.map(\.id))
        #expect(try repository.image(id: pictures[1].id)?.pageID == page.id)
    }

    @Test("The page directory lists titled pages in order")
    func directory() {
        let pages = [Page(body: "# One"), Page(body: "   "), Page(body: "Two\nmore")]
        #expect(SharedClipImport.directory(of: pages).map(\.title) == ["One", "Two"])
    }
}
