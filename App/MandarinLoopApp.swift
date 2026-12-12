import SwiftUI

@main
struct MandarinLoopApp: App {
    @State private var environment = AppEnvironment()

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(environment)
                .tint(Tokens.accent)
        }
    }
}
