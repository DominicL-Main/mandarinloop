import Foundation

/// How the app shows Chinese to a learner.
public enum LearningMode: String, Codable, CaseIterable, Equatable, Sendable {
    /// The current experience: characters, pinyin and English.
    case full
    /// Character-free: pinyin, tone marks, English and audio.
    case listenAndSpeak

    /// The writing system a learning surface should use.
    public var script: StudyScript {
        switch self {
        case .full: return .hanzi
        case .listenAndSpeak: return .pinyin
        }
    }
}

/// The writing system used for a word, line or token.
public enum StudyScript: String, Codable, Equatable, Sendable {
    case hanzi
    case pinyin
}
