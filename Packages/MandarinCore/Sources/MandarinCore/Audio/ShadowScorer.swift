import Foundation

public struct ShadowToken: Equatable, Sendable {
    public var durationMs: Double
    public var expectedTone: Tone

    public init(durationMs: Double, expectedTone: Tone) {
        self.durationMs = durationMs
        self.expectedTone = expectedTone
    }
}

public struct ShadowSyllableResult: Equatable, Sendable {
    public var index: Int
    public var expectedTone: Tone
    public var perceivedTone: Tone
    public var isCorrect: Bool
    public var hint: String?

    public init(index: Int, expectedTone: Tone, perceivedTone: Tone, isCorrect: Bool, hint: String?) {
        self.index = index
        self.expectedTone = expectedTone
        self.perceivedTone = perceivedTone
        self.isCorrect = isCorrect
        self.hint = hint
    }
}

public struct ShadowResult: Equatable, Sendable {
    public var contourScore: Double
    public var timingScore: Double
    public var overallScore: Double
    public var syllables: [ShadowSyllableResult]
    public var summary: String
    public var passed: Bool

    public init(
        contourScore: Double,
        timingScore: Double,
        overallScore: Double,
        syllables: [ShadowSyllableResult],
        summary: String,
        passed: Bool
    ) {
        self.contourScore = contourScore
        self.timingScore = timingScore
        self.overallScore = overallScore
        self.syllables = syllables
        self.summary = summary
        self.passed = passed
    }

    public static let empty = ShadowResult(
        contourScore: 0,
        timingScore: 0,
        overallScore: 0,
        syllables: [],
        summary: "No voiced speech found. Try again a little louder.",
        passed: false
    )
}

public enum ShadowScorer {

    public struct Config: Equatable, Sendable {
        public var bandFraction: Double = 0.2
        public var penaltyPerSemitone: Double = 16
        public var contourWeight: Double = 0.7
        public var timingWeight: Double = 0.3
        public var passScore: Double = 60
        public var timingSensitivity: Double = 80

        public init(
            bandFraction: Double = 0.2,
            penaltyPerSemitone: Double = 16,
            contourWeight: Double = 0.7,
            timingWeight: Double = 0.3,
            passScore: Double = 60,
            timingSensitivity: Double = 80
        ) {
            self.bandFraction = bandFraction
            self.penaltyPerSemitone = penaltyPerSemitone
            self.contourWeight = contourWeight
            self.timingWeight = timingWeight
            self.passScore = passScore
            self.timingSensitivity = timingSensitivity
        }

        public static let standard = Config()
    }

    public static func score(
        reference: [Double],
        attempt: [Double],
        tokens: [ShadowToken],
        sampleRateHz: Double = 100,
        config: Config = .standard
    ) -> ShadowResult {
        guard reference.count >= 3, attempt.count >= 3 else { return .empty }
        let alignment = DTW.align(reference: reference, attempt: attempt, bandFraction: config.bandFraction)
        guard alignment.cost.isFinite, !alignment.path.isEmpty else { return .empty }

        let scale = Double(max(reference.count, attempt.count))
        let meanCost = alignment.cost / max(1, scale)
        let contourScore = max(0, min(100, 100 - config.penaltyPerSemitone * meanCost))

        let referenceDuration = Double(reference.count) / sampleRateHz * 1000
        let attemptDuration = Double(attempt.count) / sampleRateHz * 1000
        let ratio = referenceDuration > 0 ? attemptDuration / referenceDuration : 1
        let timingScore = max(0, min(100, 100 - config.timingSensitivity * abs(log(max(ratio, 0.05)))))

        // Map every reference frame to an attempt frame using the DTW path.
        var mapping: [Int: Int] = [:]
        for step in alignment.path {
            mapping[step.referenceIndex] = step.attemptIndex
        }

        var syllables: [ShadowSyllableResult] = []
        let tokenDurations = tokens.map { max(1, $0.durationMs) }
        let totalDuration = tokenDurations.reduce(0, +)
        var cursor = 0
        for (index, token) in tokens.enumerated() {
            let share = totalDuration > 0 ? token.durationMs / totalDuration : 1 / Double(max(1, tokens.count))
            let count = max(3, Int((Double(reference.count) * share).rounded()))
            let start = min(cursor, max(0, reference.count - 1))
            let end = min(reference.count, start + count)
            guard start < end else { break }
            let attemptIndices = (start..<end).compactMap { mapping[$0] }.sorted()
            cursor = end
            guard let first = attemptIndices.first, let last = attemptIndices.last, last > first else { continue }
            var segment = Array(attempt[first...last])
            segment = PitchMath.medianFilter(segment, window: 5)
            let segmentMs = Double(segment.count) / sampleRateHz * 1000
            let verdict = ToneClassifier.verdict(
                expected: token.expectedTone,
                contour: segment,
                durationMs: segmentMs
            )
            syllables.append(
                ShadowSyllableResult(
                    index: index,
                    expectedTone: verdict.expected,
                    perceivedTone: verdict.perceived,
                    isCorrect: verdict.isCorrect,
                    hint: verdict.hint
                )
            )
        }

        let overall = config.contourWeight * contourScore + config.timingWeight * timingScore
        let wrongTones = syllables.filter { !$0.isCorrect }
        let summary: String
        if overall >= 85 {
            summary = "Excellent match. Keep that rhythm."
        } else if overall >= config.passScore {
            summary = wrongTones.isEmpty
                ? "Good contour. Watch the rhythm slightly."
                : "Good overall. Fix the tones marked below."
        } else if wrongTones.isEmpty {
            summary = "Tones are close, but the timing or pitch shape needs work."
        } else {
            summary = "Try again slowly: match the shape of each tone first."
        }

        return ShadowResult(
            contourScore: contourScore,
            timingScore: timingScore,
            overallScore: overall,
            syllables: syllables,
            summary: summary,
            passed: overall >= config.passScore
        )
    }

    /// Build the schematic reference used when no native contour is stored.
    public static func schematicReference(tokens: [ShadowToken], pointsPerSecond: Double = 100) -> [Double] {
        var contour: [Double] = []
        for token in tokens {
            let count = max(8, Int(token.durationMs / 1000 * max(20, pointsPerSecond)))
            contour.append(contentsOf: ToneClassifier.referenceContour(for: token.expectedTone, points: count))
        }
        return contour
    }
}
