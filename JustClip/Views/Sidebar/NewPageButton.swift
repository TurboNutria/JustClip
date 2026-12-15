import SwiftUI

struct NewPageButton: View {
    @Environment(\.notebook) private var notebook
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("New Page", systemImage: "plus")
                .labelStyle(.iconOnly)
                .font(.title2.weight(.bold))
                .foregroundStyle(notebook.paper)
                .frame(width: 56, height: 56)
                .background(notebook.ink, in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .shadow(color: .black.opacity(0.16), radius: 5, y: 3)
        .help("New Page")
    }
}

#Preview {
    NewPageButton {}
        .padding()
}
