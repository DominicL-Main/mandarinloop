import SwiftUI
import MandarinCore

struct RootTabView: View {
    @Environment(AppEnvironment.self) private var environment

    private var dueBadge: Int {
        _ = environment.userData.revision
        let prefs = environment.preferences.value
        var newBudget = max(0, prefs.newCardsPerDay - environment.preferences.newCardsSeenToday)
        var count = 0
        for card in environment.userData.dueCards() where !card.suspended {
            if card.reps == 0 {
                guard newBudget > 0 else { continue }
                newBudget -= 1
            }
            count += 1
        }
        return count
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
        .environment(\.studyScript, environment.preferences.value.learningMode.script)
    }
}

#Preview {
    if let environment = AppEnvironment.preview() {
        RootTabView()
            .environment(environment)
            .tint(Tokens.accent)
    }
}
