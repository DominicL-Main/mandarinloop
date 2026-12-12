import Foundation
import Observation

/// The five top-level areas. Order matches the tab bar.
enum AppTab: Hashable {
    case watch
    case learn
    case review
    case speak
    case me
}

enum LearningGoal: String, CaseIterable, Identifiable {
    case travel
    case work
    case family
    case culture
    case general

    var id: String { rawValue }

    var title: String {
        switch self {
        case .travel: return "Travel"
        case .work: return "Work"
        case .family: return "Family"
        case .culture: return "Culture"
        case .general: return "Just curious"
        }
    }
}

enum ChineseCharset: String, CaseIterable, Identifiable {
    case simplified
    case traditional

    var id: String { rawValue }
    var title: String { self == .simplified ? "Simplified" : "Traditional" }
}

/// Non-secret user preferences. Later milestones persist these in `UserProfile`.
struct UserPreferences: Equatable {
    var goal: LearningGoal = .general
    var level: Int = 1
    var charset: ChineseCharset = .simplified
    var showHanzi: Bool = true
    var showPinyin: Bool = true
    var showEnglish: Bool = true
    var toneColors: Bool = true
    var dailyMinutes: Int = 10
    var playbackSpeed: Double = 1.0
}

/// Dependency container. Every service is injected here so previews and tests can
/// swap in fakes. Filled in as milestones land.
@MainActor
@Observable
final class AppEnvironment {
    var preferences = UserPreferences()

    /// `CONTENT_BASE_URL`; an empty value means "bundled seed content only".
    let contentBaseURL: URL?

    /// Bumped whenever the local content database changes.
    var contentVersion: Int = 0

    init(preferences: UserPreferences = UserPreferences(), contentBaseURL: URL? = AppConfig.contentBaseURL) {
        self.preferences = preferences
        self.contentBaseURL = contentBaseURL
    }
}
