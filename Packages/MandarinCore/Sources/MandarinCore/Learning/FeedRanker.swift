import Foundation

/// A scored watch-feed candidate. The app builds these from content plus the
/// learner's known-word set, then asks `FeedRanker` for an order.
public struct FeedCandidate: Equatable, Sendable, Identifiable {
    public var clipID: String
    public var level: Int
    public var topic: String
    public var percentKnown: Double
    public var newWords: Int
    public var seenCount: Int
    public var topicAffinity: Double

    public var id: String { clipID }

    public init(
        clipID: String,
        level: Int = 1,
        topic: String = "",
        percentKnown: Double = 0.93,
        newWords: Int = 3,
        seenCount: Int = 0,
        topicAffinity: Double = 0.5
    ) {
        self.clipID = clipID
        self.level = level
        self.topic = topic
        self.percentKnown = percentKnown
        self.newWords = newWords
        self.seenCount = seenCount
        self.topicAffinity = topicAffinity
    }
}

/// Deterministic feed order. The formula is the one in the build guide, with
/// every constant in `Weights` so tests can state their expectations.
public enum FeedRanker {

    public struct Weights: Equatable, Sendable {
        public var knownWeight: Double = 3.0
        public var freshnessWeight: Double = 0.8
        public var affinityWeight: Double = 0.6
        public var newWordsWeight: Double = 0.4
        public var watchedPenalty: Double = 1.0

        public init(
            knownWeight: Double = 3.0,
            freshnessWeight: Double = 0.8,
            affinityWeight: Double = 0.6,
            newWordsWeight: Double = 0.4,
            watchedPenalty: Double = 1.0
        ) {
            self.knownWeight = knownWeight
            self.freshnessWeight = freshnessWeight
            self.affinityWeight = affinityWeight
            self.newWordsWeight = newWordsWeight
            self.watchedPenalty = watchedPenalty
        }

        public static let standard = Weights()
    }

    public static func score(_ candidate: FeedCandidate, weights: Weights = .standard) -> Double {
        let target = 0.93
        let closeness = max(0, 1 - abs(candidate.percentKnown - target) / target)
        let freshness = candidate.seenCount == 0 ? 1.0 : 0.0
        let affinity = min(max(candidate.topicAffinity, 0), 1)
        let newWordsFit = fit(forNewWords: candidate.newWords)
        let penalty = candidate.seenCount >= 2 ? weights.watchedPenalty : 0

        return weights.knownWeight * closeness
            + weights.freshnessWeight * freshness
            + weights.affinityWeight * affinity
            + weights.newWordsWeight * newWordsFit
            - penalty
    }

    /// Best at two to five new words. Zero new words is still useful, but not
    /// as useful as a small stretch. More than eight is a slog.
    public static func fit(forNewWords count: Int) -> Double {
        switch count {
        case ..<0: return 0
        case 0: return 0.25
        case 1: return 0.7
        case 2...5: return 1
        case 6: return 0.6
        case 7: return 0.4
        case 8: return 0.2
        default: return 0
        }
    }

    /// Stable order: score first, then a tiny seeded tie-break, then clip ID.
    public static func rank(
        _ candidates: [FeedCandidate],
        limit: Int = 50,
        seed: UInt64 = 0,
        weights: Weights = .standard
    ) -> [FeedCandidate] {
        guard limit > 0 else { return [] }
        let scored = candidates.map { candidate -> (FeedCandidate, Double) in
            let tie = unitNoise(seed: seed, clipID: candidate.clipID) * 0.001
            return (candidate, score(candidate, weights: weights) + tie)
        }
        let ordered = scored.sorted { lhs, rhs in
            if abs(lhs.1 - rhs.1) > 0.0000001 { return lhs.1 > rhs.1 }
            return lhs.0.clipID < rhs.0.clipID
        }
        return ordered.prefix(limit).map(\.0)
    }

    /// FNV-1a based noise in `0..<1`, deterministic across platforms.
    static func unitNoise(seed: UInt64, clipID: String) -> Double {
        var hash: UInt64 = 1469598103934665603
        // Mix the seed.
        var value = seed &+ 0x9E3779B97F4A7C15
        for _ in 0..<8 {
            hash ^= (value & 0xFF)
            hash = hash &* 1099511628211
            value >>= 8
        }
        for byte in clipID.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 1099511628211
        }
        return Double(hash % 10_000) / 10_000
    }
}
