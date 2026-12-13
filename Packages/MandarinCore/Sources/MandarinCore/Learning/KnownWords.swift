import Foundation

/// The share of a clip's distinct content lemmas that the learner already knows.
public enum KnownWords {

    public enum Band: String, CaseIterable, Sendable {
        case hard
        case stretch
        case sweetSpot
        case easy

        public var title: String {
            switch self {
            case .hard: return "Hard"
            case .stretch: return "Stretch"
            case .sweetSpot: return "Sweet spot"
            case .easy: return "Easy"
            }
        }

        public var explanation: String {
            switch self {
            case .hard: return "Too many new words. Save a few first."
            case .stretch: return "A useful stretch with some new words."
            case .sweetSpot: return "Ideal for learning: a few new words in known context."
            case .easy: return "Mostly review. Good for shadowing."
            }
        }
    }

    /// `0…1`. An empty lemma set counts as fully known.
    public static func percentKnown(
        lemmaIDs: Set<Int>,
        known: Set<Int>,
        properNounIDs: Set<Int> = []
    ) -> Double {
        let content = lemmaIDs.subtracting(properNounIDs)
        guard !content.isEmpty else { return 1 }
        let overlap = content.intersection(known)
        return Double(overlap.count) / Double(content.count)
    }

    public static func percentKnown(clip: Clip, known: Set<Int>, lemmas: [Int: Lemma] = [:]) -> Double {
        let proper = Set(lemmas.values.filter(\.isProper).map(\.id))
        return percentKnown(lemmaIDs: clip.lemmaIDs, known: known, properNounIDs: proper)
    }

    public static func newLemmaCount(lemmaIDs: Set<Int>, known: Set<Int>, properNounIDs: Set<Int> = []) -> Int {
        lemmaIDs.subtracting(known).subtracting(properNounIDs).count
    }

    public static func band(for percent: Double) -> Band {
        let value = min(max(percent, 0), 1)
        if value < 0.80 { return .hard }
        if value < 0.90 { return .stretch }
        if value <= 0.97 { return .sweetSpot }
        return .easy
    }

    public static func band(for clip: Clip, known: Set<Int>, lemmas: [Int: Lemma] = [:]) -> Band {
        band(for: percentKnown(clip: clip, known: known, lemmas: lemmas))
    }
}

/// Status values stored per lemma. Raw values are stable for persistence.
public enum LemmaStatus: String, Codable, CaseIterable, Sendable {
    case unknown
    case seen
    case learning
    case known

    public var title: String {
        switch self {
        case .unknown: return "New"
        case .seen: return "Seen"
        case .learning: return "Learning"
        case .known: return "Known"
        }
    }
}
