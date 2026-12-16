import SwiftUI

struct RootTabView: View {
    @Environment(AppEnvironment.self) private var environment

    private var dueBadge: Int {
        _ = environment.userData.revision
        return environment.userData.phraseDueCount()
    }

    var body: some View {
        @Bindable var environment = environment

        Group {
            if environment.preferences.value.hasCompletedOnboarding {
                TabView(selection: $environment.selectedTab) {
                    NavigationStack {
                        WatchView()
                    }
                    .tabItem { Label(AppTab.watch.title, systemImage: AppTab.watch.symbol) }
                    .tag(AppTab.watch)

                    NavigationStack {
                        LearnView()
                    }
                    .tabItem { Label(AppTab.learn.title, systemImage: AppTab.learn.symbol) }
                    .tag(AppTab.learn)

                    NavigationStack {
                        ReviewView()
                    }
                    .tabItem { Label(AppTab.review.title, systemImage: AppTab.review.symbol) }
                    .tag(AppTab.review)
                    .badge(dueBadge)

                    NavigationStack {
                        SpeakView()
                    }
                    .tabItem { Label(AppTab.speak.title, systemImage: AppTab.speak.symbol) }
                    .tag(AppTab.speak)

                    NavigationStack {
                        MeView()
                    }
                    .tabItem { Label(AppTab.me.title, systemImage: AppTab.me.symbol) }
                    .tag(AppTab.me)
                }
            } else {
                OnboardingFlow()
            }
        }
        .background(Tokens.background)
    }
}

#Preview {
    if let environment = AppEnvironment.preview() {
        RootTabView()
            .environment(environment)
            .tint(Tokens.accent)
    }
}
