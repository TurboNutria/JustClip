import JustClipDomain
import SwiftUI

struct PageRow: View {
    let page: Page

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(page.title)
                .font(.body.weight(.medium))
                .foregroundStyle(page.isBlank ? .secondary : .primary)
                .lineLimit(1)
            if !page.preview.isEmpty {
                Text(page.preview)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 2)
    }
}
