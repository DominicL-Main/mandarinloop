import Foundation

public enum RolePlayOutcome: String, Equatable, Sendable {
    case accepted
    case hint
    case fallback
}

public struct RolePlayMatchResult: Equatable, Sendable {
    public var outcome: RolePlayOutcome
    public var expectationID: String?
    public var next: String?
    public var score: Double

    public init(outcome: RolePlayOutcome, expectationID: String? = nil, next: String? = nil, score: Double = 0) {
        self.outcome = outcome
        self.expectationID = expectationID
        self.next = next
        self.score = score
    }
}

/// Fuzzy matching for scripted role-plays. Comparison is on token sets, not
/// strings, so "我想吃面条" accepts the shorter "面条" and word order is free.
public enum RolePlayMatcher {
    public static let acceptThreshold = 0.6
    public static let hintThreshold = 0.3

    private static let particles: Set<String> = ["吗", "呢", "吧", "啊", "呀"]

    public static func match(
        input: String,
        node: RolePlayNode,
        segmenter: TextSegmenting = SimpleSegmenter(),
        canonicalize: (String) -> String = { $0 }
    ) -> RolePlayMatchResult {
        let userTokens = tokenSet(for: input, segmenter: segmenter, canonicalize: canonicalize)
        guard !userTokens.isEmpty else {
            return RolePlayMatchResult(outcome: .fallback, next: node.fallbackNext, score: 0)
        }

        var bestScore = 0.0
        var bestExpectation: RolePlayExpectation?
        for expectation in node.expect {
            for accepted in expectation.accept {
                let expected = tokenSet(for: accepted, segmenter: segmenter, canonicalize: canonicalize)
                let score = similarity(userTokens, expected)
                if score > bestScore {
                    bestScore = score
                    bestExpectation = expectation
                }
            }
        }

        if bestScore >= acceptThreshold, let expectation = bestExpectation {
            return RolePlayMatchResult(
                outcome: .accepted,
                expectationID: expectation.id,
                next: expectation.next,
                score: bestScore
            )
        }
        if bestScore >= hintThreshold {
            return RolePlayMatchResult(outcome: .hint, next: node.fallbackNext, score: bestScore)
        }
        return RolePlayMatchResult(outcome: .fallback, next: node.fallbackNext, score: bestScore)
    }

    static func tokenSet(
        for text: String,
        segmenter: TextSegmenting,
        canonicalize: (String) -> String
    ) -> Set<String> {
        let normalized = canonicalize(text)
        let tokens = segmenter.segments(of: normalized)
        let cleaned = tokens.map { token in
            token.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }.filter { token in
            !token.isEmpty && !particles.contains(token) && !TextClassifier.isPunctuation(token)
        }
        return Set(cleaned)
    }

    static func similarity(_ lhs: Set<String>, _ rhs: Set<String>) -> Double {
        guard !lhs.isEmpty, !rhs.isEmpty else { return 0 }
        let overlap = lhs.intersection(rhs).count
        let smaller = min(lhs.count, rhs.count)
        let larger = max(lhs.count, rhs.count)
        let containment = Double(overlap) / Double(smaller)
        let jaccard = Double(overlap) / Double(lhs.union(rhs).count)
        var score = max(containment, jaccard)

        // A dropped or added negation changes the meaning. Do not accept it.
        let negations: Set<String> = ["不", "没", "没有", "别", "not", "no"]
        if lhs.intersection(negations).isEmpty != rhs.intersection(negations).isEmpty {
            score *= 0.5
        }
        // Very long answers that only contain the expected phrase are still a
        // hint, not a clean accept.
        if containment > jaccard && larger > smaller * 3 {
            score *= 0.85
        }
        return score
    }
}
