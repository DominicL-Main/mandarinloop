import SwiftUI

struct WatchView: View {
    var body: some View {
        PlaceholderScreen(
            title: "Watch",
            message: "Short clips with tap-to-define subtitles arrive in the next build. Seed clips are text cards, so the feed works offline from day one.",
            systemImage: "play.rectangle"
        )
        .navigationTitle("Watch")
    }
}

#Preview {
    NavigationStack { WatchView() }
}
