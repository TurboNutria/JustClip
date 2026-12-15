import SwiftUI

/// The big round + under the last page.
struct NewPageButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.title2.weight(.semibold))
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .accessibilityLabel("New Page")
    }
}

#Preview {
    NewPageButton {}
        .padding()
}
