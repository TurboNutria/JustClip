import Foundation
import Testing
@testable import JustClipDomain

@Suite("PageSearch")
struct PageSearchTests {
    let groceries = Page(body: "Groceries\n- [ ] Café beans\n- [x] Oat milk", sortKey: 1)
    let reading = Page(body: "Reading list\n[Headphones review](https://www.amazon.es/dp/123)\nAbout **coffee** gear", sortKey: 2)
    let coffee = Page(body: "Coffee notes\nGrind finer for espresso", sortKey: 3)
    var pages: [Page] { [groceries, reading, coffee] }

    @Test("An empty or blank query matches nothing")
    func emptyQuery() {
        #expect(PageSearch.results(for: "", in: pages).isEmpty)
        #expect(PageSearch.results(for: "   ", in: pages).isEmpty)
    }

    @Test("Case and accents are ignored")
    func folding() {
        #expect(PageSearch.results(for: "CAFE", in: pages).map(\.page.id) == [groceries.id])
    }

    @Test("Every word must appear, in any order and on any line")
    func allWords() {
        #expect(PageSearch.results(for: "milk beans", in: pages).map(\.page.id) == [groceries.id])
        #expect(PageSearch.results(for: "milk espresso", in: pages).isEmpty)
    }

    @Test("Markdown syntax isn't searched, but link addresses are")
    func markdownAndLinks() {
        #expect(PageSearch.results(for: "amazon", in: pages).map(\.page.id) == [reading.id])
        #expect(PageSearch.results(for: "**", in: pages).isEmpty)
        #expect(PageSearch.results(for: "[x]", in: pages).isEmpty)
    }

    @Test("Title matches come first, then the rest in sidebar order")
    func ranking() {
        let results = PageSearch.results(for: "coffee", in: pages)
        #expect(results.map(\.page.id) == [coffee.id, reading.id])
        #expect(results[0].snippet == nil)
        #expect(results[1].snippet == "About coffee gear")
    }

    @Test("Blank pages and picture lines never match")
    func blankAndAttachments() {
        let blank = Page(body: "  ")
        let picture = Page(body: "Trip\n\(ImageReference.markdown(for: UUID()))")
        #expect(PageSearch.results(for: "image", in: [blank, picture]).isEmpty)
        #expect(PageSearch.results(for: "justclip", in: [picture]).isEmpty)
    }

    @Test("Long snippets start near the first match")
    func trimming() {
        let line = "This is a rather long line of text that eventually mentions the word kettle near its end"
        let trimmed = PageSearch.trimmed(line, around: ["kettle"])
        #expect(trimmed.hasPrefix("…"))
        #expect(trimmed.hasSuffix("kettle near its end"))
        #expect(PageSearch.trimmed("Short kettle", around: ["kettle"]) == "Short kettle")
    }

    @Test("Match ranges cover every occurrence of every word")
    func ranges() {
        let text = "Café and cafe, then tea"
        let ranges = PageSearch.matchRanges(of: ["cafe", "tea"], in: text)
        #expect(ranges.map { String(text[$0]) } == ["Café", "cafe", "tea"])
    }
}

@Suite("PageSearch.searchableText")
struct SearchableTextTests {
    @Test("Spotlight text has no markdown or picture lines, but keeps link addresses")
    func text() {
        let body = "# Trip\n- [ ] **Pack** bags\n[Hotel](https://hotel.example)\n\(ImageReference.markdown(for: UUID()))"
        #expect(PageSearch.searchableText(of: body) == "Trip\nPack bags\nHotel https://hotel.example")
    }
}
