import Foundation

/// One placement-test question. The bank is deliberately small and authored,
/// not generated: a wrong answer key would place learners badly.
public struct PlacementItem: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var hsk: Int
    public var prompt: String
    public var options: [String]
    public var answerIndex: Int

    public init(id: String, hsk: Int, prompt: String, options: [String], answerIndex: Int) {
        self.id = id
        self.hsk = hsk
        self.prompt = prompt
        self.options = options
        self.answerIndex = answerIndex
    }

    public var answer: String {
        guard options.indices.contains(answerIndex) else { return "" }
        return options[answerIndex]
    }
}

public enum PlacementBank {
    public static let items: [PlacementItem] = [
        PlacementItem(id: "p1_hello", hsk: 1, prompt: "What does 你好 mean?",
                      options: ["hello", "goodbye", "thank you", "sorry"], answerIndex: 0),
        PlacementItem(id: "p1_thanks", hsk: 1, prompt: "What does 谢谢 mean?",
                      options: ["please", "thank you", "good night", "excuse me"], answerIndex: 1),
        PlacementItem(id: "p1_water", hsk: 1, prompt: "What does 水 mean?",
                      options: ["fire", "rice", "water", "tea"], answerIndex: 2),
        PlacementItem(id: "p1_eat", hsk: 1, prompt: "What does 吃饭 mean?",
                      options: ["to drink tea", "to eat a meal", "to cook", "to sleep"], answerIndex: 1),

        PlacementItem(id: "p2_time", hsk: 2, prompt: "What does 时间 mean?",
                      options: ["weather", "time", "place", "reason"], answerIndex: 1),
        PlacementItem(id: "p2_because", hsk: 2, prompt: "What does 因为 mean?",
                      options: ["because", "although", "therefore", "if"], answerIndex: 0),
        PlacementItem(id: "p2_sick", hsk: 2, prompt: "What does 生病 mean?",
                      options: ["to be tired", "to be hungry", "to fall ill", "to be busy"], answerIndex: 2),
        PlacementItem(id: "p2_fast", hsk: 2, prompt: "What does 快 mean?",
                      options: ["slow", "far", "fast", "quiet"], answerIndex: 2),

        PlacementItem(id: "p3_environment", hsk: 3, prompt: "What does 环境 mean?",
                      options: ["environment", "culture", "exercise", "experience"], answerIndex: 0),
        PlacementItem(id: "p3_believe", hsk: 3, prompt: "What does 相信 mean?",
                      options: ["to doubt", "to believe", "to remember", "to explain"], answerIndex: 1),
        PlacementItem(id: "p3_habit", hsk: 3, prompt: "What does 习惯 mean?",
                      options: ["hobby", "holiday", "habit", "homework"], answerIndex: 2),
        PlacementItem(id: "p3_need", hsk: 3, prompt: "What does 需要 mean?",
                      options: ["to need", "to refuse", "to repeat", "to forget"], answerIndex: 0),

        PlacementItem(id: "p4_interview", hsk: 4, prompt: "What does 采访 mean?",
                      options: ["to interview", "to translate", "to celebrate", "to compare"], answerIndex: 0),
        PlacementItem(id: "p4_competition", hsk: 4, prompt: "What does 竞争 mean?",
                      options: ["cooperation", "competition", "conversation", "condition"], answerIndex: 1),
        PlacementItem(id: "p4_postpone", hsk: 4, prompt: "What does 推迟 mean?",
                      options: ["to cancel", "to postpone", "to prepare", "to refuse"], answerIndex: 1),
        PlacementItem(id: "p4_impression", hsk: 4, prompt: "What does 印象 mean?",
                      options: ["expression", "imagination", "impression", "instruction"], answerIndex: 2),
    ]
}

/// Adaptive placement: start in the middle, step up after a correct answer and
/// down after a wrong one. The final estimate is the share of correct answers,
/// not the last level reached, so one lucky answer cannot inflate the result.
public struct PlacementSession: Sendable {
    public let bank: [PlacementItem]
    public let maximumItems: Int
    public private(set) var currentLevel: Int
    public private(set) var askedIDs: Set<String>
    public private(set) var correctCount: Int
    public private(set) var answeredCount: Int

    public init(
        bank: [PlacementItem] = PlacementBank.items,
        startLevel: Int = 2,
        maximumItems: Int = 10
    ) {
        self.bank = bank
        self.maximumItems = maximumItems
        self.currentLevel = min(max(startLevel, 1), 4)
        self.askedIDs = []
        self.correctCount = 0
        self.answeredCount = 0
    }

    public var isFinished: Bool {
        answeredCount >= maximumItems
    }

    /// The next unanswered item closest to the current level. Deterministic.
    public mutating func nextItem() -> PlacementItem? {
        guard !isFinished else { return nil }
        let candidates = bank.filter { !askedIDs.contains($0.id) }
        guard !candidates.isEmpty else { return nil }
        let sorted = candidates.sorted { lhs, rhs in
            let left = abs(lhs.hsk - currentLevel)
            let right = abs(rhs.hsk - currentLevel)
            if left != right { return left < right }
            return lhs.id < rhs.id
        }
        guard let item = sorted.first else { return nil }
        askedIDs.insert(item.id)
        return item
    }

    public mutating func record(item: PlacementItem, correct: Bool) {
        answeredCount += 1
        if correct { correctCount += 1 }
        if correct {
            currentLevel = min(4, currentLevel + 1)
        } else {
            currentLevel = max(1, currentLevel - 1)
        }
    }

    /// 1–4. At least half right gives level 2, three quarters gives 3, and
    /// almost everything right gives 4.
    public var estimatedLevel: Int {
        guard answeredCount > 0 else { return 1 }
        let ratio = Double(correctCount) / Double(answeredCount)
        switch ratio {
        case ..<0.5: return 1
        case ..<0.75: return 2
        case ..<0.9: return 3
        default: return 4
        }
    }
}

/// Leech-free initial known seed: mark lemmas at or below the estimated level
/// if their frequency rank is inside `frequencyLimit`. The user can edit later.
public enum PlacementSeeder {
    public static func initialKnownIDs(
        estimatedLevel: Int,
        lemmas: [Lemma],
        frequencyLimit: Int = 500
    ) -> Set<Int> {
        let level = min(max(estimatedLevel, 1), 4)
        return Set(
            lemmas.filter { lemma in
                lemma.hsk >= 1 && lemma.hsk <= level && lemma.freq > 0 && lemma.freq <= frequencyLimit
            }.map(\.id)
        )
    }
}
