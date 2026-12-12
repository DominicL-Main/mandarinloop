import SwiftUI

struct LearnView: View {
    var body: some View {
        PlaceholderScreen(
            title: "Learn",
            message: "Guided units, a lesson runner, the Tone Lab and the pinyin chart arrive in milestone M4.",
            systemImage: "book"
        )
        .navigationTitle("Learn")
    }
}

#Preview {
    NavigationStack { LearnView() }
}
