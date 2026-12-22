import SwiftUI

/// Temporary screen for tabs whose content hasn't been built yet.
struct PlaceholderTabView: View {
    let title: String
    let systemImage: String

    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                title,
                systemImage: systemImage,
                description: Text("Coming soon.")
            )
            .navigationTitle(title)
        }
    }
}

#Preview {
    PlaceholderTabView(title: "Requests", systemImage: "clock.badge.checkmark")
}
