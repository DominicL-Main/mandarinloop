import Foundation
import Observation
import MandarinCore

/// The five top-level areas. Order matches the tab bar.
enum AppTab: String, Hashable, CaseIterable, Identifiable {
    case watch
    case learn
    case review
    case speak
    case me

    var id: String { rawValue }

    var title: String {
        switch self {
        case .watch: return "Watch"
        case .learn: return "Learn"
        case .review: return "Review"
        case .speak: return "Speak"
        case .me: return "Me"
        }
    }

    var symbol: String {
        switch self {
        case .watch: return "play.rectangle"
        case .learn: return "book"
        case .review: return "rectangle.on.rectangle.angled"
        case .speak: return "mic"
        case .me: return "person.crop.circle"
        }
    }
}

enum LearningGoal: String, Codable, CaseIterable, Hashable, Identifiable, Sendable {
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

    var explanation: String {
        switch self {
        case .travel: return "Directions, food, hotels and getting around."
        case .work: return "Meetings, email and everyday office talk."
        case .family: return "Family, feelings and home life."
        case .culture: return "Films, food, history and saying things well."
        case .general: return "A balanced mix of everything."
        }
    }

    var symbol: String {
        switch self {
        case .travel: return "airplane"
        case .work: return "briefcase"
        case .family: return "house"
        case .culture: return "theatermasks"
        case .general: return "sparkles"
        }
    }
}

enum ChineseCharset: String, Codable, CaseIterable, Hashable, Identifiable, Sendable {
    case simplified
    case traditional

    var id: String { rawValue }
    var title: String { self == .simplified ? "Simplified" : "Traditional" }
    var example: String { self == .simplified ? "汉语" : "漢語" }
}

/// Non-secret preferences, persisted in UserDefaults. API keys never live here.
struct UserPreferences: Codable, Equatable, Sendable {
    var goal: LearningGoal = .general
    var level: Int = 1
    var charset: ChineseCharset = .simplified
    var showHanzi: Bool = true
    var showPinyin: Bool = true
    var showEnglish: Bool = true
    var toneColors: Bool = true
    var dailyMinutes: Int = 10
    var playbackSpeed: Double = 1.0
    var reminderEnabled: Bool = false
    var reminderHour: Int = 19
    var newCardsPerDay: Int = 10
    var newCardsDay: String? = nil
    var newCardsSeen: Int? = nil
    var hasCompletedOnboarding: Bool = false
    var onboardingStepRaw: String = "welcome"
    /// Character-free learning. The default keeps the current experience.
    var learningMode: LearningMode = .full
    /// Phrase sources selected in the Review tab.
    var phraseSources: [PhraseSourceKind] = [.watchAll, .lessons, .rolePlays]
    /// Direction focus for phrase study sessions.
    var phrasePracticeMode: PhrasePracticeMode = .mixed

    private enum CodingKeys: String, CodingKey {
        case goal
        case level
        case charset
        case showHanzi
        case showPinyin
        case showEnglish
        case toneColors
        case dailyMinutes
        case playbackSpeed
        case reminderEnabled
        case reminderHour
        case newCardsPerDay
        case newCardsDay
        case newCardsSeen
        case hasCompletedOnboarding
        case onboardingStepRaw
        case learningMode
        case phraseSources
        case phrasePracticeMode
    }
}

// Old preference files have no `learningMode` key. Decode each field with a
// default so an upgrade never resets the learner's settings or onboarding step.
extension UserPreferences {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        goal = try container.decodeIfPresent(LearningGoal.self, forKey: .goal) ?? goal
        level = try container.decodeIfPresent(Int.self, forKey: .level) ?? level
        charset = try container.decodeIfPresent(ChineseCharset.self, forKey: .charset) ?? charset
        showHanzi = try container.decodeIfPresent(Bool.self, forKey: .showHanzi) ?? showHanzi
        showPinyin = try container.decodeIfPresent(Bool.self, forKey: .showPinyin) ?? showPinyin
        showEnglish = try container.decodeIfPresent(Bool.self, forKey: .showEnglish) ?? showEnglish
        toneColors = try container.decodeIfPresent(Bool.self, forKey: .toneColors) ?? toneColors
        dailyMinutes = try container.decodeIfPresent(Int.self, forKey: .dailyMinutes) ?? dailyMinutes
        playbackSpeed = try container.decodeIfPresent(Double.self, forKey: .playbackSpeed) ?? playbackSpeed
        reminderEnabled = try container.decodeIfPresent(Bool.self, forKey: .reminderEnabled) ?? reminderEnabled
        reminderHour = try container.decodeIfPresent(Int.self, forKey: .reminderHour) ?? reminderHour
        newCardsPerDay = try container.decodeIfPresent(Int.self, forKey: .newCardsPerDay) ?? newCardsPerDay
        newCardsDay = try container.decodeIfPresent(String.self, forKey: .newCardsDay)
        newCardsSeen = try container.decodeIfPresent(Int.self, forKey: .newCardsSeen)
        hasCompletedOnboarding = try container.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding) ?? hasCompletedOnboarding
        onboardingStepRaw = try container.decodeIfPresent(String.self, forKey: .onboardingStepRaw) ?? onboardingStepRaw
        // Decode the raw value so a mode written by a newer build, or a value
        // of the wrong type, does not fail the whole decode and reset every
        // preference.
        if let rawMode = try? container.decodeIfPresent(String.self, forKey: .learningMode),
           let mode = LearningMode(rawValue: rawMode) {
            learningMode = mode
        }
        if let rawSources = try? container.decodeIfPresent([String].self, forKey: .phraseSources) {
            let parsed = rawSources.compactMap(PhraseSourceKind.init(rawValue:))
            if !parsed.isEmpty {
                phraseSources = PhraseSourceKind.allCases.filter { parsed.contains($0) }
            }
        }
        if let rawPractice = try? container.decodeIfPresent(String.self, forKey: .phrasePracticeMode),
           let practiceMode = PhrasePracticeMode(rawValue: rawPractice) {
            phrasePracticeMode = practiceMode
        }
    }
}

@MainActor
@Observable
final class PreferencesStore {
    private static let key = "mandarinloop.preferences.v1"
    private let defaults: UserDefaults
    var value: UserPreferences {
        didSet { persist() }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode(UserPreferences.self, from: data) {
            self.value = decoded
        } else {
            self.value = UserPreferences()
        }
    }

    func reset() {
        value = UserPreferences()
    }

    var newCardsSeenToday: Int {
        let today = Streak.dayKey(for: Date())
        return value.newCardsDay == today ? (value.newCardsSeen ?? 0) : 0
    }

    func recordNewCardSeen() {
        let today = Streak.dayKey(for: Date())
        if value.newCardsDay == today {
            value.newCardsSeen = (value.newCardsSeen ?? 0) + 1
        } else {
            value.newCardsDay = today
            value.newCardsSeen = 1
        }
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: Self.key)
    }
}
