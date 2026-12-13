import Foundation

public enum Tone: Int, Codable, CaseIterable, Sendable {
    case first = 1
    case second = 2
    case third = 3
    case fourth = 4
    case neutral = 5

    public var title: String {
        switch self {
        case .first: return "1st tone"
        case .second: return "2nd tone"
        case .third: return "3rd tone"
        case .fourth: return "4th tone"
        case .neutral: return "Neutral tone"
        }
    }

    public var shortName: String {
        switch self {
        case .first: return "1"
        case .second: return "2"
        case .third: return "3"
        case .fourth: return "4"
        case .neutral: return "0"
        }
    }

    public var shapeHint: String {
        switch self {
        case .first: return "High and level"
        case .second: return "Rising, like a question"
        case .third: return "Low, dipping, then up"
        case .fourth: return "Sharp fall"
        case .neutral: return "Short and light"
        }
    }
}

public struct ToneVerdict: Equatable, Sendable {
    public var expected: Tone
    public var perceived: Tone
    public var isCorrect: Bool
    public var confidence: Double
    public var hint: String?

    public init(expected: Tone, perceived: Tone, isCorrect: Bool, confidence: Double, hint: String?) {
        self.expected = expected
        self.perceived = perceived
        self.isCorrect = isCorrect
        self.confidence = confidence
        self.hint = hint
    }
}

public enum ToneClassifier {

    public struct Config: Equatable, Sendable {
        public var minimumDurationMs: Double = 180
        public var flatRangeSemitones: Double = 2.5
        public var riseSemitones: Double = 2.5
        public var fallSemitones: Double = 3.0
        public var dipSemitones: Double = 1.0
        public var neutralRangeSemitones: Double = 1.0

        public init(
            minimumDurationMs: Double = 180,
            flatRangeSemitones: Double = 2.5,
            riseSemitones: Double = 2.5,
            fallSemitones: Double = 3.0,
            dipSemitones: Double = 1.0,
            neutralRangeSemitones: Double = 1.0
        ) {
            self.minimumDurationMs = minimumDurationMs
            self.flatRangeSemitones = flatRangeSemitones
            self.riseSemitones = riseSemitones
            self.fallSemitones = fallSemitones
            self.dipSemitones = dipSemitones
            self.neutralRangeSemitones = neutralRangeSemitones
        }

        public static let standard = Config()
    }

    public static func classify(
        contour: [Double],
        durationMs: Double,
        config: Config = .standard
    ) -> Tone {
        guard contour.count >= 3 else { return .neutral }
        if durationMs < config.minimumDurationMs { return .neutral }

        let first = contour.first ?? 0
        let last = contour.last ?? 0
        let lowest = contour.min() ?? 0
        let highest = contour.max() ?? 0
        let range = highest - lowest
        let net = last - first
        let median = PitchMath.median(contour)
        let dipPosition = contour.firstIndex(of: lowest) ?? 0
        let interiorDip = dipPosition > 0 && dipPosition < contour.count - 1

        if range < config.neutralRangeSemitones && durationMs < 300 {
            return .neutral
        }
        if net <= -config.fallSemitones && first - last >= config.fallSemitones * 0.8 {
            return .fourth
        }
        if net >= config.riseSemitones {
            return .second
        }
        if interiorDip,
           lowest <= min(first, last) - config.dipSemitones,
           median < 0.5 {
            return .third
        }
        if range < config.flatRangeSemitones {
            return .first
        }
        // A shallow interior dip is still closer to a third tone than to flat.
        if interiorDip && lowest < median - 0.5 {
            return .third
        }
        return net < 0 ? .fourth : .first
    }

    public static func verdict(
        expected: Tone,
        contour: [Double],
        durationMs: Double,
        config: Config = .standard
    ) -> ToneVerdict {
        let perceived = classify(contour: contour, durationMs: durationMs, config: config)
        return ToneVerdict(
            expected: expected,
            perceived: perceived,
            isCorrect: perceived == expected,
            confidence: confidence(expected: expected, perceived: perceived, contour: contour),
            hint: perceived == expected ? nil : hint(for: expected)
        )
    }

    static func confidence(expected: Tone, perceived: Tone, contour: [Double]) -> Double {
        if expected == perceived { return 0.9 }
        let range = (contour.max() ?? 0) - (contour.min() ?? 0)
        return min(0.85, max(0.25, 0.45 + range / 20))
    }

    static func hint(for tone: Tone) -> String {
        switch tone {
        case .first: return "Keep it high and steady; do not let it drift."
        case .second: return "It sounded flat. Let it rise at the end."
        case .third: return "Drop low first, then lift. A shallow dip is not enough."
        case .fourth: return "Fall firmly from high to low."
        case .neutral: return "Make it short and light, without a full tone."
        }
    }

    /// Schematic contours used when a recorded reference is not available.
    public static func referenceContour(for tone: Tone, points: Int = 30) -> [Double] {
        let anchors: [Double]
        switch tone {
        case .first: anchors = [0.5, 0.6, 0.55, 0.5, 0.5]
        case .second: anchors = [-2.2, -1.6, -0.6, 1.4, 3.0]
        case .third: anchors = [-1.0, -2.4, -3.4, -2.0, -0.8]
        case .fourth: anchors = [3.2, 2.2, 0.6, -1.4, -3.2]
        case .neutral: anchors = [0, -0.3, -0.4, -0.2, 0]
        }
        return interpolate(anchors: anchors, points: max(3, points))
    }

    public static func interpolate(anchors: [Double], points: Int) -> [Double] {
        guard anchors.count >= 2, points >= 2 else { return anchors }
        return (0..<points).map { index in
            let position = Double(index) / Double(points - 1) * Double(anchors.count - 1)
            let lower = min(anchors.count - 1, Int(position))
            let upper = min(anchors.count - 1, lower + 1)
            let fraction = position - Double(lower)
            return anchors[lower] + (anchors[upper] - anchors[lower]) * fraction
        }
    }
}
