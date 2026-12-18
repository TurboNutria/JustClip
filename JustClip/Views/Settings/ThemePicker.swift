import SwiftUI

struct ThemePicker: View {
    @AppStorage(NotebookTheme.storageKey) private var theme = NotebookTheme.automatic
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Section("Paper & Ink") {
            ForEach(NotebookTheme.allCases, id: \.self) { option in
                let palette = option.palette(for: scheme)
                Button {
                    theme = option
                } label: {
                    HStack(spacing: 12) {
                        Text(verbatim: "Aa")
                            .font(.system(.title3, design: .serif).weight(.medium))
                            .foregroundStyle(palette.ink)
                            .frame(width: 52, height: 40)
                            .background(palette.background, in: .rect(cornerRadius: 9))
                            .accessibilityHidden(true)
                        Text(option.name)
                        Spacer()
                        if theme == option {
                            Image(systemName: "checkmark")
                                .fontWeight(.semibold)
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(theme == option ? .isSelected : [])
            }
        }
    }
}
