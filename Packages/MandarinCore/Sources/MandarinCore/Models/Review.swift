import Foundation

/// The four grades a learner can give a review card.
public enum Rating: Int, Codable, CaseIterable, Sendable {
    case again = 1
    case hard = 2
    case good = 3
    case easy = 4

    public var title: String {
        switch self {
        case .again: return "Again"
        case .hard: return "Hard"
        case .good: return "Good"
        case .easy: return "Easy"
        }
    }
}

/// Scheduling state of one card. The review log stores every change, so this
/// value can be rebuilt from the log in a future sync feature.
public struct CardState: Codable, Equatable, Sendable {
    public enum Phase: String, Codable, Sendable {
        case new
        case learning
        case review
        case relearning
    }

    public var phase: Phase
    public var due: Date
    public var intervalDays: Double
    public var ease: Double
    public var reps: Int
    public var lapses: Int

    public init(
        phase: Phase = .new,
        due: Date = Date(),
        intervalDays: Double = 0,
        ease: Double = 2.5,
        reps: Int = 0,
        lapses: Int = 0
    ) {
        self.phase = phase
        self.due = due
        self.intervalDays = intervalDays
        self.ease = ease
        self.reps = reps
        self.lapses = lapses
    }

    public static func new(due: Date) -> CardState {
        CardState(phase: .new, due: due)
    }

    /// A card is due when its due date has passed.
    public func isDue(at date: Date) -> Bool {
        due <= date
    }
}

/// The single seam that lets the app swap SM-2 style scheduling for FSRS.
public protocol Scheduler: Sendable {
    func next(card: CardState, rating: Rating, now: Date) -> CardState
}

public extension Scheduler {
    /// Due dates for all four buttons, used for the interval previews.
    func preview(card: CardState, now: Date) -> [Rating: Date] {
        var result: [Rating: Date] = [:]
        for rating in Rating.allCases {
            result[rating] = next(card: card, rating: rating, now: now).due
        }
        return result
    }
}

/// SM-2 style scheduler with learning steps of 10 minutes, 1 day and 3 days.
/// Constants are explicit so tests and the UI can reason about them.
public struct SimpleScheduler: Scheduler {
    public struct Config: Sendable {
        public var againMinutes: Double
        public var hardDays: Double
        public var goodDays: Double
        public var easyDays: Double
        public var initialEase: Double
        public var minimumEase: Double
        public var maximumEase: Double
        public var maximumIntervalDays: Double

        public init(
            againMinutes: Double = 10,
            hardDays: Double = 1,
            goodDays: Double = 3,
            easyDays: Double = 4,
            initialEase: Double = 2.5,
            minimumEase: Double = 1.3,
            maximumEase: Double = 3.0,
            maximumIntervalDays: Double = 365 * 4
        ) {
            self.againMinutes = againMinutes
            self.hardDays = hardDays
            self.goodDays = goodDays
            self.easyDays = easyDays
            self.initialEase = initialEase
            self.minimumEase = minimumEase
            self.maximumEase = maximumEase
            self.maximumIntervalDays = maximumIntervalDays
        }

        public static let standard = Config()
    }

    public let config: Config

    public init(config: Config = .standard) {
        self.config = config
    }

    public func next(card: CardState, rating: Rating, now: Date) -> CardState {
        var result = card
        result.reps = card.reps + 1

        let isEarly = card.phase == .new || card.phase == .learning || card.phase == .relearning

        switch rating {
        case .again:
            result.phase = .relearning
            result.intervalDays = config.againMinutes / (24 * 60)
            result.ease = clamp(card.ease - 0.2)
            result.lapses = card.lapses + 1

        case .hard:
            result.phase = .review
            result.intervalDays = isEarly ? config.hardDays : max(card.intervalDays * 1.2, 1)
            result.ease = clamp(card.ease - 0.15)

        case .good:
            result.phase = .review
            if isEarly {
                result.intervalDays = card.phase == .new ? config.goodDays : max(config.hardDays, config.goodDays)
            } else {
                result.intervalDays = card.intervalDays * card.ease
            }
            result.ease = clamp(card.ease)

        case .easy:
            result.phase = .review
            if isEarly {
                result.intervalDays = config.easyDays
            } else {
                result.intervalDays = card.intervalDays * card.ease * 1.3
            }
            result.ease = clamp(card.ease + 0.15)
        }

        result.intervalDays = min(max(result.intervalDays, config.againMinutes / (24 * 60)), config.maximumIntervalDays)
        result.due = now.addingTimeInterval(result.intervalDays * 24 * 60 * 60)
        return result
    }

    private func clamp(_ ease: Double) -> Double {
        min(max(ease, config.minimumEase), config.maximumEase)
    }
}
