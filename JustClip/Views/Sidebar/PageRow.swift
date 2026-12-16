import JustClipDomain
import SwiftUI

/// One page in the list: a tile in the page's colour (with what kind of page it is),
/// the title, when it was edited, and the most telling detail about its content.
struct PageRow: View {
    @Environment(\.notebook) private var notebook
    let page: Page
    var drawing: (UUID) -> Drawing? = { _ in nil }
    var image: (UUID) -> PageImage? = { _ in nil }
    /// While searching: the query's words, highlighted, and the line that matched.
    var match: Match?

    struct Match {
        let terms: [String]
        let snippet: String?
    }

    private var overview: PageOverview { PageOverview.of(page.body) }
    private var tint: Color { page.displayColor.color }

    var body: some View {
        HStack(spacing: 12) {
            KindTile(kind: overview.kind, tint: tint, isBlank: page.isBlank)

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(highlighted(page.title))
                        .font(.system(.headline, design: .serif))
                        .foregroundStyle(page.isBlank ? notebook.ink.opacity(0.7) : notebook.ink)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if page.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.caption2)
                            .foregroundStyle(tint)
                            .accessibilityLabel("Pinned")
                    }
                    if !page.isBlank {
                        Text(RelativeStamp.string(for: page.modifiedAt))
                            .font(.caption)
                            .foregroundStyle(notebook.ink.opacity(0.7))
                            .monospacedDigit()
                    }
                }
                detail
            }
        }
        .frame(minHeight: 44)
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }

    private func highlighted(_ text: String) -> AttributedString {
        guard let match else { return AttributedString(text) }
        return SearchHighlight.attributed(text, terms: match.terms, color: tint)
    }

    @ViewBuilder
    private var detail: some View {
        if let snippet = match?.snippet {
            Text(highlighted(snippet))
                .font(.subheadline)
                .foregroundStyle(notebook.ink.opacity(0.7))
                .lineLimit(2)
        } else {
            overviewDetail
        }
    }

    @ViewBuilder
    private var overviewDetail: some View {
        switch overview.kind {
        case .checklist(let done, let total):
            Text("\(done) of \(total) done")
                .font(.subheadline)
                .foregroundStyle(notebook.ink.opacity(0.7))
        case .link(let host):
            let preview = page.title == host ? overview.snippet : host
            if !preview.isEmpty && preview != page.title {
                Text(preview)
                    .font(.subheadline)
                    .foregroundStyle(notebook.ink.opacity(0.7))
                    .lineLimit(1)
            }
        case .drawing(let id):
            DrawingThumbnail(drawing: drawing(id))
                .frame(height: 36)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .image(let id):
            ImageThumbnail(image: image(id))
                .frame(height: 44)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .text:
            if !overview.snippet.isEmpty {
                Text(overview.snippet)
                    .font(.subheadline)
                    .foregroundStyle(notebook.ink.opacity(0.7))
                    .lineLimit(2)
            } else if page.isBlank {
                Text("Start typing")
                    .font(.caption)
                    .foregroundStyle(notebook.ink.opacity(0.7))
            }
        }
    }
}

/// Marks a search's words in a row, with a wash of the page's colour.
enum SearchHighlight {
    static func attributed(_ text: String, terms: [String], color: Color) -> AttributedString {
        var attributed = AttributedString(text)
        for range in PageSearch.matchRanges(of: terms, in: text) {
            guard let attributedRange = Range(range, in: attributed) else { continue }
            attributed[attributedRange].backgroundColor = color.opacity(0.25)
        }
        return attributed
    }
}

/// The coloured square at the start of a row, showing what kind of page it is.
private struct KindTile: View {
    let kind: PageOverview.Kind
    let tint: Color
    let isBlank: Bool

    @ScaledMetric private var size = 34.0

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(tint.opacity(isBlank ? 0.08 : 0.13))
            symbol
                .font(.body.weight(.medium))
                .foregroundStyle(tint)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var symbol: some View {
        switch kind {
        case .checklist(let done, let total):
            Image(systemName: total > 0 && done == total ? "checkmark.circle.fill" : "checklist")
        case .link:
            Image(systemName: "link")
        case .drawing:
            Image(systemName: "scribble")
        case .image:
            Image(systemName: "photo")
        case .text:
            Image(systemName: isBlank ? "plus" : "text.alignleft")
        }
    }
}

#Preview {
    List {
        PageRow(page: Page(body: "Test clip\nGroceries for Saturday, then the bakery on the way back"))
        PageRow(page: Page(body: "https://amzn.eu/d/06DdMBgM"))
        PageRow(page: Page(body: "Launch ideas\n- [x] Share extension\n- [ ] Widget\n- [x] Hotkey\n- [ ] Icon"))
        PageRow(page: Page(body: ""))
    }
}
