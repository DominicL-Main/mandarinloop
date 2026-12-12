import SwiftUI

struct RootTabView: View {
    @State private var selection: AppTab = .watch

    var body: some View {
        TabView(selection: $selection) {
            NavigationStack {
                WatchView()
            }
            .tabItem { Label("Watch", systemImage: "play.rectangle") }
            .tag(AppTab.watch)

            NavigationStack {
                LearnView()
            }
            .tabItem { Label("Learn", systemImage: "book") }
            .tag(AppTab.learn)

            NavigationStack {
                ReviewView()
            }
            .tabItem { Label("Review", systemImage: "rectangle.on.rectangle.angled") }
            .tag(AppTab.review)

            NavigationStack {
                SpeakView()
            }
            .tabItem { Label("Speak", systemImage: "mic") }
            .tag(AppTab.speak)

            NavigationStack {
                MeView()
            }
            .tabItem { Label("Me", systemImage: "person.crop.circle") }
            .tag(AppTab.me)
        }
    }
}

#Preview {
    RootTabView()
        .environment(AppEnvironment())
}
