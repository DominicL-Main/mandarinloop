import Foundation

/// Compile-time configuration. Nothing secret belongs in this file.
enum AppConfig {
    /// Static host base URL for content packs and media, e.g. `https://content.example.com`.
    /// `nil` or empty means the app uses the bundled seed only and makes no network calls.
    static let contentBaseURLString = ""

    static var contentBaseURL: URL? {
        let trimmed = contentBaseURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return URL(string: trimmed)
    }

    /// Identifies the bundled seed content. Bump when `Resources/Seed` changes.
    static let seedContentVersion = 1

    static var marketingVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
    }

    static var buildNumber: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }
}
