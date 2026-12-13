import SwiftUI

@main
struct MandarinLoopApp: App {
    @State private var environment: AppEnvironment?
    @State private var startupError: String?

    init() {
        do {
            let environment = try AppEnvironment.live()
            _environment = State(initialValue: environment)
            _startupError = State(initialValue: nil)
        } catch {
            _environment = State(initialValue: nil)
            _startupError = State(initialValue: error.localizedDescription)
        }
    }

    var body: some Scene {
        WindowGroup {
            if let environment = environment {
                RootTabView()
                    .environment(environment)
                    .tint(Tokens.accent)
                    .task { environment.start() }
            } else {
                StartupErrorView(message: startupError ?? "The local database is unavailable.")
            }
        }
    }
}
