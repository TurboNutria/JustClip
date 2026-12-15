import Foundation
import Testing
@testable import JustClipDomain

@Suite("PageColor")
struct PageColorTests {
    @Test("A page without a picked colour always gets the same one")
    func automaticIsStable() {
        let id = UUID()
        #expect(PageColor.automatic(for: id) == PageColor.automatic(for: id))
        #expect(Page(id: id).displayColor == PageColor.automatic(for: id))
        #expect(Page(id: id, color: .teal).displayColor == .teal)
    }

    @Test("Pages without a colour get one in list order, never matching the page above")
    func filled() {
        let pages = [Page(body: "a"), Page(body: "b", color: .pink), Page(body: "c"), Page(body: "d")]
        let changed = PageColor.filled(pages)
        #expect(changed.map(\.body) == ["a", "c", "d"])
        #expect(changed.map(\.color) == [.orange, PageColor.pink.next(), PageColor.pink.next().next()])
        #expect(PageColor.filled(changed).isEmpty)
    }

    @Test("Next walks the palette and wraps around")
    func next() {
        #expect(PageColor.orange.next() == .blue)
        #expect(PageColor.allCases.last?.next() == PageColor.allCases.first)
    }
}

@Suite("PageOverview")
struct PageOverviewTests {
    @Test("Checklists show progress")
    func checklist() {
        let overview = PageOverview.of("Groceries\n- [x] milk\n- [ ] eggs\n- [ ] bread")
        #expect(overview.kind == .checklist(done: 1, total: 3))
    }

    @Test("Links show their site, from markdown links or bare URLs")
    func link() {
        #expect(PageOverview.of("Reading\n[A post](https://www.example.com/a)").kind == .link(host: "example.com"))
        #expect(PageOverview.of("https://amzn.eu/d/06DdMBgM").kind == .link(host: "amzn.eu"))
    }

    @Test("Drawings show a thumbnail")
    func drawing() {
        let id = UUID()
        #expect(PageOverview.of("Sketch\n" + DrawingReference.markdown(for: id)).kind == .drawing(id: id))
    }

    @Test("Text pages show up to two lines after the title, without markup")
    func text() {
        let overview = PageOverview.of("# Title\nSome **bold** words\nsecond line\nthird")
        #expect(overview.kind == .text)
        #expect(overview.snippet == "Some bold words second line")
    }
}

@Suite("Link titles")
struct LinkTitleTests {
    @Test("A page that's just a link is titled by its site")
    func bareURLTitle() {
        #expect(Page(body: "https://amzn.eu/d/06DdMBgM").title == "amzn.eu")
        #expect(Page(body: "https://www.swift.org/blog\nnotes").title == "swift.org")
        #expect(Page(body: "[Amazon](https://amzn.eu/d/1)").title == "Amazon")
        #expect(Page(body: "Read https://x.y later").title == "Read https://x.y later")
    }
}
