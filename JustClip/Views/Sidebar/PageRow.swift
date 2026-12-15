import JustClipDomain
import SwiftUI

/// One page in the list: a tile in the page's colour (with what kind of page it is),
/// the title, when it was edited, and the most telling detail about its content.
struct PageRow: View {
    let page: Page
    var isSelected = false
    var drawing: (UUID) -> Drawing? = { _ in nil }

    private var overview: PageOverview { PageOverview.of(page.body) }
    private var tint: Color { page.displayColor.color }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            KindTile(kind: overview.kind, tint: tint, isBlank: page.isBlank)

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(page.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(isSelected ? tint : page.isBlank ? Ink.secondary : Ink.primary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if !page.isBlank {
                        Text(RelativeStamp.string(for: page.modifiedAt))
                            .font(.caption)
                            .foregroundStyle(Ink.tertiary)
                            .monospacedDigit()
                    }
                }
                detail
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var detail: some View {
        switch overview.kind {
        case .checklist(let done, let total):
            VStack(alignment: .leading, spacing: 5) {
                Text("\(done) of \(total) done")
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
                ProgressView(value: Double(done), total: Double(max(total, 1)))
                    .tint(tint)
            }
        case .link(let host):
            HStack(spacing: 6) {
                Text(host)
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(tint.opacity(0.15), in: .capsule)
                    .foregroundStyle(tint)
                if !overview.snippet.isEmpty && overview.snippet != host {
                    Text(overview.snippet)
                        .font(.caption)
                        .foregroundStyle(Ink.secondary)
                        .lineLimit(1)
                }
            }
        case .drawing(let id):
            DrawingThumbnail(drawing: drawing(id))
                .frame(height: 36)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .text:
            if !overview.snippet.isEmpty {
                Text(overview.snippet)
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
                    .lineLimit(2)
            } else if page.isBlank {
                Text("Start typing")
                    .font(.caption)
                    .foregroundStyle(Ink.tertiary)
            }
        }
    }
}

/// Concrete label colours. The sidebar recolours semantic styles (`.primary`,
/// `.secondary`) with the app accent when a row is selected; these stay put, so a
/// selected row reads in its page's colour instead.
private enum Ink {
    static let primary = Color(PlatformColor.label)
    static let secondary = Color(PlatformColor.secondaryLabel)
    static let tertiary = Color(PlatformColor.tertiaryLabel)
}

/// The coloured square at the start of a row, showing what kind of page it is.
private struct KindTile: View {
    let kind: PageOverview.Kind
    let tint: Color
    let isBlank: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(tint.opacity(isBlank ? 0.12 : 0.2))
            symbol
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tint)
        }
        .frame(width: 32, height: 32)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var symbol: some View {
        switch kind {
        case .checklist(let done, let total):
            ZStack {
                Circle().stroke(tint.opacity(0.3), lineWidth: 2.5)
                Circle()
                    .trim(from: 0, to: total == 0 ? 0 : CGFloat(done) / CGFloat(total))
                    .stroke(tint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 16, height: 16)
        case .link:
            Image(systemName: "link")
        case .drawing:
            Image(systemName: "scribble")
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
