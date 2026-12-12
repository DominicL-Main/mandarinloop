import SwiftUI

struct SpeakView: View {
    var body: some View {
        PlaceholderScreen(
            title: "Speak",
            message: "Shadowing with pitch feedback and scripted role-plays arrive in milestone M5. AI conversation is optional and needs your own key.",
            systemImage: "mic"
        )
        .navigationTitle("Speak")
    }
}

#Preview {
    NavigationStack { SpeakView() }
}
