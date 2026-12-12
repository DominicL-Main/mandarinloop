import SwiftUI

struct ReviewView: View {
    var body: some View {
        PlaceholderScreen(
            title: "Review",
            message: "Spaced repetition arrives in milestone M3. Nothing is due yet because the deck is empty.",
            systemImage: "rectangle.on.rectangle.angled"
        )
        .navigationTitle("Review")
    }
}

#Preview {
    NavigationStack { ReviewView() }
}
