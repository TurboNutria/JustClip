import SwiftUI

/// The big round + under the last page, in the colour the new page will get.
struct NewPageButton: View {
    var tint: Color = .accentColor
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .background(
                    LinearGradient(
                        colors: [tint, tint.mix(with: .black, by: 0.15)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    in: .circle
                )
                .shadow(color: tint.opacity(0.35), radius: 10, y: 5)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel("New Page")
    }
}

#Preview {
    NewPageButton(tint: .orange) {}
        .padding()
}
