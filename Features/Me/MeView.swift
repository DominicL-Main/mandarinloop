import SwiftUI

struct MeView: View {
    var body: some View {
        PlaceholderScreen(
            title: "Me",
            message: "Streaks, goals, saved clips and settings arrive in milestone M7. There is no account and nothing leaves your device.",
            systemImage: "person.crop.circle"
        )
        .navigationTitle("Me")
    }
}

#Preview {
    NavigationStack { MeView() }
}
