import Foundation

// MARK: - Sources and modes

/// Where a phrase can come from. The learner picks any mix in the Review tab.
public enum PhraseSourceKind: String, Codable, Hashable, CaseIterable, Sendable, Identifiable {
    case watchAll
    case watchSaved
    case watchWatched
    case lessons
    case rolePlays
    case deckWords

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .watchAll: return "Watch clips"
        case .watchSaved: return "Saved clips"
        case .watchWatched: return "Watched clips"
        case .lessons: return "Learn lessons"
        case .rolePlays: return "Role-plays"
        case .deckWords: return "My deck words"
        }
    }

    public var subtitle: String {
        switch self {
        case .watchAll: return "Every phrase from the Watch tab."
        case .watchSaved: return "Phrases from clips you saved."
        case .watchWatched: return "Phrases from clips you played."
        case .lessons: return "Phrases and chunks from Learn."
        case .rolePlays: return "Lines from Speak role-plays."
        case .deckWords: return "Phrases with words in your deck."
        }
    }
}

/// How a study session asks questions.
public enum PhrasePracticeMode: String, Codable, Hashable, CaseIterable, Sendable, Identifiable {
    case mixed
    case listen
    case speak

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .mixed: return "Listen + speak"
        case .listen: return "Listen → speak meaning"
        case .speak: return "English → speak Mandarin"
        }
    }

    public var subtitle: String {
        switch self {
        case .mixed: return "Hear Mandarin and say the meaning, then hear English and say it in Mandarin."
        case .listen: return "Hear Mandarin and say the English meaning out loud."
        case .speak: return "Hear English and say the phrase in Mandarin out loud."
        }
    }
}

// MARK: - Phrases and mastery

/// One phrase the learner can study. A phrase is a full line, not a single word.
public struct StudyPhrase: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var hanzi: String
    public var pinyin: String
    public var english: String
    public var sourceTitle: String
    public var clipID: String?
    public var lineID: String?

    public init(
        id: String,
        hanzi: String,
        pinyin: String = "",
        english: String,
        sourceTitle: String = "",
        clipID: String? = nil,
        lineID: String? = nil
    ) {
        self.id = id
        self.hanzi = hanzi
        self.pinyin = pinyin
        self.english = english
        self.sourceTitle = sourceTitle
        self.clipID = clipID
        self.lineID = lineID
    }
}

public enum PhraseSkill: String, Codable, Hashable, Sendable {
    case meaning
    case production
}

public enum PhraseQuestionKind: String, Codable, Hashable, Sendable {
    /// Legacy kinds kept so saved progress still decodes. New sessions never
    /// create them.
    case listenChoice
    case listenType
    /// Hear Mandarin, say the English meaning.
    case listenSpeak
    /// See English, say the Mandarin phrase.
    case produceSpeak

    public var skill: PhraseSkill {
        switch self {
        case .listenChoice, .listenType, .listenSpeak: return .meaning
        case .produceSpeak: return .production
        }
    }

    public var title: String {
        switch self {
        case .listenChoice: return "Listen and choose the meaning"
        case .listenType: return "Listen and type the meaning"
        case .listenSpeak: return "Listen and say the meaning"
        case .produceSpeak: return "Say it in Mandarin"
        }
    }
}

/// Mastery for one phrase. Listening and speaking grow separately, so a phrase
/// is mastered only after success in both directions.
public struct PhraseMasteryState: Codable, Equatable, Sendable {
    public static let masteryTarget = 3

    public var phraseID: String
    public var meaningMastery: Int
    public var productionMastery: Int
    public var correctCount: Int
    public var wrongCount: Int
    public var maintenanceReviews: Int
    public var introducedAt: Date
    public var lastReviewedAt: Date?
    public var nextDueAt: Date?
    public var lastQuestionKind: PhraseQuestionKind?

    public init(
        phraseID: String,
        meaningMastery: Int = 0,
        productionMastery: Int = 0,
        correctCount: Int = 0,
        wrongCount: Int = 0,
        maintenanceReviews: Int = 0,
        introducedAt: Date = Date(),
        lastReviewedAt: Date? = nil,
        nextDueAt: Date? = nil,
        lastQuestionKind: PhraseQuestionKind? = nil
    ) {
        self.phraseID = phraseID
        self.meaningMastery = meaningMastery
        self.productionMastery = productionMastery
        self.correctCount = correctCount
        self.wrongCount = wrongCount
        self.maintenanceReviews = maintenanceReviews
        self.introducedAt = introducedAt
        self.lastReviewedAt = lastReviewedAt
        self.nextDueAt = nextDueAt
        self.lastQuestionKind = lastQuestionKind
    }

    public var totalPoints: Int {
        meaningMastery + productionMastery
    }

    public var maxPoints: Int {
        Self.masteryTarget * 2
    }

    public var progress: Double {
        Double(totalPoints) / Double(max(1, maxPoints))
    }

    /// Full mastery means three correct listening answers and three correct
    /// speaking answers.
    public var isMastered: Bool {
        meaningMastery >= Self.masteryTarget && productionMastery >= Self.masteryTarget
    }

    /// Mastery for the direction a session is practising.
    public func isMastered(for mode: PhrasePracticeMode) -> Bool {
        switch mode {
        case .mixed: return isMastered
        case .listen: return meaningMastery >= Self.masteryTarget
        case .speak: return productionMastery >= Self.masteryTarget
        }
    }

    public var levelTitle: String {
        if isMastered { return "Mastered" }
        switch totalPoints {
        case 0: return "New"
        case 1...2: return "Getting started"
        case 3...4: return "Almost there"
        default: return "One step away"
        }
    }

    /// Applies one answer. A correct answer moves the practised direction up by
    /// one; a wrong answer moves it down by one, so mastery has to be earned
    /// again after a slip.
    public mutating func apply(kind: PhraseQuestionKind, correct: Bool, now: Date) {
        let wasMastered = isMastered
        lastQuestionKind = kind
        lastReviewedAt = now

        if correct {
            correctCount += 1
            switch kind.skill {
            case .meaning:
                meaningMastery = min(Self.masteryTarget, meaningMastery + 1)
            case .production:
                productionMastery = min(Self.masteryTarget, productionMastery + 1)
            }
        } else {
            wrongCount += 1
            switch kind.skill {
            case .meaning:
                meaningMastery = max(0, meaningMastery - 1)
            case .production:
                productionMastery = max(0, productionMastery - 1)
            }
        }

        if isMastered {
            if !wasMastered {
                maintenanceReviews = 1
            } else {
                maintenanceReviews += 1
            }
            let intervals: [Double] = [1, 3, 7, 14, 30, 60]
            let index = min(max(maintenanceReviews - 1, 0), intervals.count - 1)
            nextDueAt = now.addingTimeInterval(intervals[index] * 24 * 60 * 60)
        } else {
            maintenanceReviews = 0
            if !correct {
                nextDueAt = now.addingTimeInterval(10 * 60)
            } else {
                switch totalPoints {
                case 0...1: nextDueAt = now.addingTimeInterval(10 * 60)
                case 2...3: nextDueAt = now.addingTimeInterval(4 * 60 * 60)
                default: nextDueAt = now.addingTimeInterval(24 * 60 * 60)
                }
            }
        }
    }
}

public struct PhraseProgressSummary: Equatable, Sendable {
    public var introduced: Int
    public var mastered: Int
    public var listeningReady: Int
    public var speakingReady: Int
    public var due: Int

    public init(introduced: Int = 0, mastered: Int = 0, listeningReady: Int = 0, speakingReady: Int = 0, due: Int = 0) {
        self.introduced = introduced
        self.mastered = mastered
        self.listeningReady = listeningReady
        self.speakingReady = speakingReady
        self.due = due
    }

    public var inProgress: Int {
        max(0, introduced - mastered)
    }
}

// MARK: - Answer checking

public struct PhraseSpeechMatch: Equatable, Sendable {
    public var isCorrect: Bool
    public var similarity: Double
    public var feedback: String

    public init(isCorrect: Bool, similarity: Double, feedback: String) {
        self.isCorrect = isCorrect
        self.similarity = similarity
        self.feedback = feedback
    }
}

/// A spoken answer broken into the parts the learner got, missed, or added.
/// The part strings stay in the target language so the UI can show Hanzi in
/// full mode and pinyin or English when characters are hidden.
public struct PhraseAnswerReview: Equatable, Sendable {
    public var isCorrect: Bool
    public var similarity: Double
    public var feedback: String
    public var heard: String
    public var gotParts: [String]
    public var missingParts: [String]
    public var extraParts: [String]

    public init(
        isCorrect: Bool,
        similarity: Double,
        feedback: String,
        heard: String,
        gotParts: [String] = [],
        missingParts: [String] = [],
        extraParts: [String] = []
    ) {
        self.isCorrect = isCorrect
        self.similarity = similarity
        self.feedback = feedback
        self.heard = heard
        self.gotParts = gotParts
        self.missingParts = missingParts
        self.extraParts = extraParts
    }
}

/// Offline answer checks. English typing tolerates small wording differences.
/// Mandarin speech uses character similarity for a Hanzi transcript and
/// toneless pinyin similarity for typed pinyin or Latin transcripts.
public enum PhraseAnswerChecker {
    private static let englishStopWords: Set<String> = [
        "a", "an", "the", "to", "of", "in", "on", "at", "is", "are", "am",
        "be", "do", "does", "did", "please", "it", "i",
    ]

    public static func normalizeChinese(_ text: String) -> String {
        var output = ""
        for scalar in text.unicodeScalars {
            if isHanziScalar(scalar) || CharacterSet.alphanumerics.contains(scalar) {
                output.unicodeScalars.append(scalar)
            }
        }
        return output.lowercased()
    }

    public static func normalizeEnglish(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        var tokens: [String] = []
        var buffer = ""
        for character in folded {
            if character.isLetter || character.isNumber {
                buffer.append(character)
            } else if !buffer.isEmpty {
                tokens.append(buffer)
                buffer = ""
            }
        }
        if !buffer.isEmpty { tokens.append(buffer) }

        let mapped = tokens.map { token -> String in
            switch token {
            case "ok": return "okay"
            case "thank", "thanks": return "thanks"
            default: return token
            }
        }
        return mapped.joined(separator: " ")
    }

    public static func similarity(_ lhs: String, _ rhs: String) -> Double {
        let a = Array(lhs)
        let b = Array(rhs)
        if a.isEmpty && b.isEmpty { return 1 }
        if a.isEmpty || b.isEmpty { return 0 }
        var previous = Array(0...b.count)
        var current = Array(repeating: 0, count: b.count + 1)
        for i in 1...a.count {
            current[0] = i
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
            }
            swap(&previous, &current)
        }
        let distance = previous[b.count]
        return 1 - Double(distance) / Double(max(a.count, b.count))
    }

    public static func checkEnglish(_ input: String, expected: String) -> Bool {
        let answer = normalizeEnglish(input)
        let target = normalizeEnglish(expected)
        guard !answer.isEmpty, !target.isEmpty else { return false }
        if answer == target { return true }

        let answerWords = Set(answer.split(separator: " ").map(String.init).filter { !englishStopWords.contains($0) })
        let targetWords = Set(target.split(separator: " ").map(String.init).filter { !englishStopWords.contains($0) })
        if !answerWords.isEmpty && !targetWords.isEmpty {
            let overlap = Double(answerWords.intersection(targetWords).count) / Double(max(answerWords.count, targetWords.count))
            if overlap >= 0.8 { return true }
        }
        return similarity(answer, target) >= 0.88
    }

    /// Breaks an English spoken answer into target words the learner got,
    /// target words still missing, and extra words they said instead.
    public static func reviewEnglish(spoken: String, expected: String) -> PhraseAnswerReview {
        let trimmed = spoken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            let targetWords = normalizedWords(expected, droppingStopWords: true)
            return PhraseAnswerReview(
                isCorrect: false,
                similarity: 0,
                feedback: "I did not hear anything. Tap the microphone and try again.",
                heard: trimmed,
                missingParts: targetWords
            )
        }
        let correct = checkEnglish(trimmed, expected: expected)
        let answerNormalized = normalizeEnglish(trimmed)
        let targetNormalized = normalizeEnglish(expected)
        let score = similarity(answerNormalized, targetNormalized)
        let targetWords = normalizedWords(expected, droppingStopWords: true)
        let answerWords = normalizedWords(trimmed, droppingStopWords: true)
        var remaining = answerWords
        var got: [String] = []
        var missing: [String] = []
        for word in targetWords {
            if let index = remaining.firstIndex(of: word) {
                got.append(word)
                remaining.remove(at: index)
            } else {
                missing.append(word)
            }
        }
        if correct {
            got = targetWords
            missing = []
            remaining = []
        }
        let feedback: String
        if correct {
            feedback = "That matches."
        } else if !missing.isEmpty {
            feedback = "Some parts are missing or different."
        } else {
            feedback = "That is not the phrase yet."
        }
        return PhraseAnswerReview(
            isCorrect: correct,
            similarity: score,
            feedback: feedback,
            heard: trimmed,
            gotParts: got,
            missingParts: missing,
            extraParts: remaining
        )
    }

    /// Breaks a Mandarin spoken answer into pinyin words or Hanzi characters
    /// the learner got, missed, or added.
    public static func reviewMandarin(spoken: String, phrase: StudyPhrase) -> PhraseAnswerReview {
        let trimmed = spoken.trimmingCharacters(in: .whitespacesAndNewlines)
        let match = checkMandarin(spoken: trimmed, phrase: phrase)
        let hasHanzi = TextClassifier.containsHanzi(trimmed)
        var targetUnits: [String] = []
        var heardUnits: [String] = []
        if hasHanzi {
            targetUnits = normalizeChinese(phrase.hanzi).map { String($0) }
            heardUnits = normalizeChinese(trimmed).map { String($0) }
        } else {
            targetUnits = pinyinUnits(phrase.pinyin)
        }

        var got: [String] = []
        var missing: [String] = []
        var extra: [String] = []

        if trimmed.isEmpty {
            missing = targetUnits
        } else if hasHanzi {
            var remaining = heardUnits
            for unit in targetUnits {
                if let index = remaining.firstIndex(of: unit) {
                    got.append(unit)
                    remaining.remove(at: index)
                } else {
                    missing.append(unit)
                }
            }
            extra = remaining
        } else if !targetUnits.isEmpty {
            let heardPlain = PinyinFormatter.plain(trimmed)
            var searchStart = heardPlain.startIndex
            var leftover = ""
            for unit in targetUnits {
                let plainUnit = PinyinFormatter.plain(unit)
                guard !plainUnit.isEmpty else { continue }
                if let range = heardPlain.range(of: plainUnit, range: searchStart..<heardPlain.endIndex) {
                    if searchStart < range.lowerBound {
                        leftover += String(heardPlain[searchStart..<range.lowerBound])
                    }
                    got.append(unit)
                    searchStart = range.upperBound
                } else {
                    missing.append(unit)
                }
            }
            if searchStart < heardPlain.endIndex {
                leftover += String(heardPlain[searchStart...])
            }
            if !leftover.isEmpty {
                extra = [leftover]
            }
        }

        if match.isCorrect {
            got = targetUnits
            missing = []
            extra = []
        }

        let feedback: String
        if match.isCorrect {
            feedback = match.feedback
        } else if !missing.isEmpty || !extra.isEmpty {
            feedback = "Some parts are missing or different."
        } else {
            feedback = match.feedback
        }
        return PhraseAnswerReview(
            isCorrect: match.isCorrect,
            similarity: match.similarity,
            feedback: feedback,
            heard: trimmed,
            gotParts: got,
            missingParts: missing,
            extraParts: extra
        )
    }

    private static func normalizedWords(_ text: String, droppingStopWords: Bool) -> [String] {
        let all = normalizeEnglish(text).split(separator: " ").map(String.init)
        guard droppingStopWords else { return all }
        let content = all.filter { !englishStopWords.contains($0) }
        return content.isEmpty ? all : content
    }

    private static func pinyinUnits(_ pinyin: String) -> [String] {
        pinyin
            .split(whereSeparator: { $0 == " " || $0 == "'" || $0 == "-" })
            .map(String.init)
            .filter { !$0.isEmpty }
    }

    public static func checkMandarin(spoken: String, phrase: StudyPhrase) -> PhraseSpeechMatch {
        let trimmed = spoken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return PhraseSpeechMatch(
                isCorrect: false,
                similarity: 0,
                feedback: "I did not hear anything. Tap the microphone and try again."
            )
        }

        let targetHanzi = normalizeChinese(phrase.hanzi)
        let targetPinyin = PinyinFormatter.plain(phrase.pinyin)
        let hasHanzi = TextClassifier.containsHanzi(trimmed)

        var best = 0.0
        var exact = false
        if hasHanzi, !targetHanzi.isEmpty {
            let heard = normalizeChinese(trimmed)
            best = similarity(heard, targetHanzi)
            exact = heard == targetHanzi
        } else if !targetPinyin.isEmpty {
            let heard = PinyinFormatter.plain(trimmed)
            best = similarity(heard, targetPinyin)
            exact = heard == targetPinyin
        } else if !targetHanzi.isEmpty {
            let heard = normalizeChinese(trimmed)
            best = similarity(heard, targetHanzi)
            exact = heard == targetHanzi
        }

        let threshold = hasHanzi ? 0.78 : 0.86
        let isCorrect = exact || best >= threshold
        let feedback: String
        if exact {
            feedback = "That matches."
        } else if isCorrect {
            feedback = "Close enough. Keep the tones clear."
        } else if best >= 0.5 {
            feedback = "You are close. Check the missing or extra syllables."
        } else {
            feedback = "Not quite yet. Listen to the target and try again."
        }
        return PhraseSpeechMatch(isCorrect: isCorrect, similarity: best, feedback: feedback)
    }

    private static func isHanziScalar(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF, 0x20000...0x2FA1F:
            return true
        default:
            return false
        }
    }
}

// MARK: - Questions and session engine

public struct PhraseQuestion: Equatable, Identifiable, Sendable {
    public var id: Int
    public var phrase: StudyPhrase
    public var kind: PhraseQuestionKind
    /// True when the phrase is already at mastery and is back for keep-up.
    public var isMaintenance: Bool

    public init(
        id: Int,
        phrase: StudyPhrase,
        kind: PhraseQuestionKind,
        isMaintenance: Bool = false
    ) {
        self.id = id
        self.phrase = phrase
        self.kind = kind
        self.isMaintenance = isMaintenance
    }
}

/// A Quizlet-style phrase session. It keeps a small active pool, repeats a
/// missed phrase after two other questions, introduces new phrases slowly as
/// older ones reach mastery, and brings mastered phrases back for keep-up.
public struct PhraseQuizSession: Sendable {
    public struct Configuration: Equatable, Sendable {
        public var practiceMode: PhrasePracticeMode
        public var maxQuestions: Int
        public var newPhrasesPerSession: Int
        public var activeLimit: Int

        public init(
            practiceMode: PhrasePracticeMode = .mixed,
            maxQuestions: Int = 20,
            newPhrasesPerSession: Int = 3,
            activeLimit: Int = 6
        ) {
            self.practiceMode = practiceMode
            self.maxQuestions = max(1, maxQuestions)
            self.newPhrasesPerSession = max(0, newPhrasesPerSession)
            self.activeLimit = max(1, activeLimit)
        }
    }

    public struct AnswerOutcome: Equatable, Sendable {
        public var state: PhraseMasteryState
        public var isCorrect: Bool
        public var phraseBecameMastered: Bool
        public var phraseMasteredBefore: Bool
        public var introducedNewPhrase: Bool
        public var finished: Bool
    }

    private struct Revisit: Equatable, Sendable {
        var phraseID: String
        var readyAt: Int
    }

    public let configuration: Configuration
    public let candidates: [StudyPhrase]
    public private(set) var states: [String: PhraseMasteryState]
    public private(set) var activeIDs: [String] = []
    public private(set) var seenPhraseIDs: [String] = []
    public private(set) var seenNewPhraseIDs: [String] = []
    public private(set) var current: PhraseQuestion?
    public private(set) var answeredCount: Int = 0
    public private(set) var correctCount: Int = 0
    public private(set) var wrongCount: Int = 0
    public private(set) var introducedCount: Int = 0
    public private(set) var finished: Bool = false

    private let phraseByID: [String: StudyPhrase]
    private var pendingNew: [StudyPhrase] = []
    private var newPhraseIDs: Set<String> = []
    private var newBudget: Int
    private var revisitQueue: [Revisit] = []
    private var servedCounts: [String: Int] = [:]
    private var lastAskedAt: [String: Int] = [:]
    private var questionSerial: Int = 0

    public init?(
        phrases: [StudyPhrase],
        states: [String: PhraseMasteryState] = [:],
        configuration: Configuration = Configuration(),
        now: Date = Date(),
        seed: UInt64 = 1
    ) {
        var seen = Set<String>()
        var unique: [StudyPhrase] = []
        for phrase in phrases where seen.insert(phrase.id).inserted {
            unique.append(phrase)
        }
        guard !unique.isEmpty else { return nil }

        self.configuration = configuration
        self.candidates = unique
        self.states = states
        self.phraseByID = Dictionary(uniqueKeysWithValues: unique.map { ($0.id, $0) })
        self.newBudget = configuration.newPhrasesPerSession
        self.pendingNew = unique.filter { states[$0.id] == nil }

        seedActivePool(now: now)
        advance(now: now)
    }

    // MARK: Public helpers

    public var activePhrases: [StudyPhrase] {
        activeIDs.compactMap { phraseByID[$0] }
    }

    public var seenPhrases: [StudyPhrase] {
        seenPhraseIDs.compactMap { phraseByID[$0] }
    }

    public var masteredPhraseIDs: [String] {
        seenPhraseIDs.filter { states[$0]?.isMastered(for: configuration.practiceMode) == true }
    }

    /// Number of phrases that were new at the start of this session and were
    /// actually answered. Unseen phrases added right before the session ends
    /// are not counted.
    public var newPhrasesStudiedCount: Int {
        seenNewPhraseIDs.count
    }

    public func state(for phraseID: String) -> PhraseMasteryState? {
        states[phraseID]
    }

    // MARK: Answering

    @discardableResult
    public mutating func answer(
        correct: Bool,
        now: Date = Date()
    ) -> AnswerOutcome? {
        guard let question = current, !finished else { return nil }
        let phrase = question.phrase
        let beforeState = states[phrase.id] ?? PhraseMasteryState(phraseID: phrase.id, introducedAt: now)
        let masteredBeforeMode = beforeState.isMastered(for: configuration.practiceMode)
        let masteredBeforeOverall = beforeState.isMastered

        var nextState = beforeState
        nextState.apply(kind: question.kind, correct: correct, now: now)
        states[phrase.id] = nextState

        answeredCount += 1
        if correct {
            correctCount += 1
        } else {
            wrongCount += 1
        }
        if !seenPhraseIDs.contains(phrase.id) {
            seenPhraseIDs.append(phrase.id)
        }
        if newPhraseIDs.contains(phrase.id) && !seenNewPhraseIDs.contains(phrase.id) {
            seenNewPhraseIDs.append(phrase.id)
        }

        revisitQueue.removeAll { $0.phraseID == phrase.id }
        if !correct {
            revisitQueue.append(Revisit(phraseID: phrase.id, readyAt: answeredCount + 2))
        } else if nextState.isMastered(for: configuration.practiceMode) {
            revisitQueue.append(Revisit(phraseID: phrase.id, readyAt: answeredCount + 4))
        }

        let masteredAfterMode = nextState.isMastered(for: configuration.practiceMode)
        let masteredAfterOverall = nextState.isMastered
        var introduced = false
        if !masteredBeforeMode && masteredAfterMode && answeredCount < configuration.maxQuestions {
            introduced = introduceNewPhrase(now: now)
        }

        current = nil
        advance(now: now)
        if current == nil {
            finished = true
        }

        return AnswerOutcome(
            state: nextState,
            isCorrect: correct,
            phraseBecameMastered: !masteredBeforeOverall && masteredAfterOverall,
            phraseMasteredBefore: masteredBeforeOverall,
            introducedNewPhrase: introduced,
            finished: finished
        )
    }

    // MARK: Pool and question building

    private mutating func seedActivePool(now: Date) {
        let existing = candidates.filter { states[$0.id] != nil }
        let existingUnmastered = existing.filter { !(states[$0.id]?.isMastered(for: configuration.practiceMode) ?? false) }
        let existingMastered = existing.filter { states[$0.id]?.isMastered(for: configuration.practiceMode) ?? false }

        let dueUnmastered = sortedByDue(existingUnmastered.filter { isDue($0.id, now: now) })
        let restUnmastered = sortedByDue(existingUnmastered.filter { !isDue($0.id, now: now) })
        let dueMastered = sortedByRecency(existingMastered.filter { isDue($0.id, now: now) })
        let restMastered = sortedByRecency(existingMastered.filter { !isDue($0.id, now: now) })

        var unmasteredCount = 0
        for phrase in dueUnmastered + restUnmastered where unmasteredCount < configuration.activeLimit {
            activeIDs.append(phrase.id)
            unmasteredCount += 1
        }

        var maintenanceCount = 0
        var maintenanceSlot = 2
        for phrase in dueMastered where maintenanceCount < 2 && !activeIDs.contains(phrase.id) {
            activeIDs.append(phrase.id)
            revisitQueue.append(Revisit(phraseID: phrase.id, readyAt: maintenanceSlot))
            maintenanceSlot += 3
            maintenanceCount += 1
        }

        if activeIDs.isEmpty {
            for phrase in restMastered.prefix(2) {
                activeIDs.append(phrase.id)
                revisitQueue.append(Revisit(phraseID: phrase.id, readyAt: maintenanceSlot))
                maintenanceSlot += 3
            }
        }

        let hasUnmasteredActive = activeIDs.contains {
            !(states[$0]?.isMastered(for: configuration.practiceMode) ?? false)
        }
        if activeIDs.isEmpty {
            for _ in 0..<min(2, newBudget) {
                _ = introduceNewPhrase(now: now)
            }
        } else if !hasUnmasteredActive {
            _ = introduceNewPhrase(now: now)
        }
    }

    @discardableResult
    private mutating func introduceNewPhrase(now: Date) -> Bool {
        guard introducedCount < newBudget, !pendingNew.isEmpty else { return false }
        let next = pendingNew.removeFirst()
        if !activeIDs.contains(next.id) {
            activeIDs.append(next.id)
        }
        if states[next.id] == nil {
            states[next.id] = PhraseMasteryState(phraseID: next.id, introducedAt: now)
        }
        newPhraseIDs.insert(next.id)
        introducedCount += 1
        return true
    }

    private mutating func addMaintenanceIfNeeded() {
        let mastered = candidates.filter {
            states[$0.id]?.isMastered(for: configuration.practiceMode) == true && !activeIDs.contains($0.id)
        }
        for phrase in sortedByRecency(mastered).prefix(2) {
            activeIDs.append(phrase.id)
        }
    }

    private mutating func advance(now: Date) {
        current = nil
        guard answeredCount < configuration.maxQuestions else {
            finished = true
            return
        }

        if let index = revisitQueue.firstIndex(where: { $0.readyAt <= answeredCount }) {
            let revisit = revisitQueue.remove(at: index)
            if let phrase = phraseByID[revisit.phraseID], states[revisit.phraseID] != nil {
                current = makeQuestion(for: phrase)
                finished = false
                return
            }
        }

        var active = activePhrases
        var unmastered = active.filter { !(states[$0.id]?.isMastered(for: configuration.practiceMode) ?? false) }

        if unmastered.isEmpty && introduceNewPhrase(now: now) {
            active = activePhrases
            unmastered = active.filter { !(states[$0.id]?.isMastered(for: configuration.practiceMode) ?? false) }
        }

        if unmastered.isEmpty && active.isEmpty {
            addMaintenanceIfNeeded()
            active = activePhrases
            unmastered = active.filter { !(states[$0.id]?.isMastered(for: configuration.practiceMode) ?? false) }
        }

        let pool = unmastered.isEmpty ? active : unmastered
        guard let chosen = choosePhrase(from: pool, maintenance: unmastered.isEmpty) else {
            finished = true
            return
        }
        current = makeQuestion(for: chosen)
        finished = false
    }

    private func choosePhrase(from pool: [StudyPhrase], maintenance: Bool) -> StudyPhrase? {
        pool.min { lhs, rhs in
            let leftServed = servedCounts[lhs.id] ?? 0
            let rightServed = servedCounts[rhs.id] ?? 0
            if maintenance {
                let leftAsked = lastAskedAt[lhs.id] ?? -1
                let rightAsked = lastAskedAt[rhs.id] ?? -1
                if leftAsked != rightAsked { return leftAsked < rightAsked }
                if leftServed != rightServed { return leftServed < rightServed }
                return lhs.id < rhs.id
            }
            if leftServed != rightServed { return leftServed < rightServed }
            let leftPoints = states[lhs.id]?.totalPoints ?? 0
            let rightPoints = states[rhs.id]?.totalPoints ?? 0
            if leftPoints != rightPoints { return leftPoints < rightPoints }
            let leftAsked = lastAskedAt[lhs.id] ?? -1
            let rightAsked = lastAskedAt[rhs.id] ?? -1
            if leftAsked != rightAsked { return leftAsked < rightAsked }
            return lhs.id < rhs.id
        }
    }

    private mutating func makeQuestion(for phrase: StudyPhrase) -> PhraseQuestion {
        let state = states[phrase.id] ?? PhraseMasteryState(phraseID: phrase.id)
        let kind = questionKind(for: state)

        questionSerial += 1
        servedCounts[phrase.id, default: 0] += 1
        lastAskedAt[phrase.id] = questionSerial
        return PhraseQuestion(
            id: questionSerial,
            phrase: phrase,
            kind: kind,
            isMaintenance: state.isMastered(for: configuration.practiceMode)
        )
    }

    private func questionKind(for state: PhraseMasteryState) -> PhraseQuestionKind {
        switch configuration.practiceMode {
        case .listen:
            return .listenSpeak
        case .speak:
            return .produceSpeak
        case .mixed:
            if state.meaningMastery < state.productionMastery {
                return .listenSpeak
            }
            if state.productionMastery < state.meaningMastery {
                return .produceSpeak
            }
            if state.meaningMastery == 0 {
                return .listenSpeak
            }
            if state.lastQuestionKind == .produceSpeak {
                return .listenSpeak
            }
            if state.lastQuestionKind == .listenSpeak || state.lastQuestionKind == .listenChoice || state.lastQuestionKind == .listenType {
                return .produceSpeak
            }
            return .listenSpeak
        }
    }

    private func isDue(_ phraseID: String, now: Date) -> Bool {
        guard let state = states[phraseID] else { return true }
        guard let due = state.nextDueAt else { return true }
        return due <= now
    }

    private func sortedByDue(_ phrases: [StudyPhrase]) -> [StudyPhrase] {
        phrases.sorted { lhs, rhs in
            let leftDue = states[lhs.id]?.nextDueAt ?? .distantPast
            let rightDue = states[rhs.id]?.nextDueAt ?? .distantPast
            if leftDue != rightDue { return leftDue < rightDue }
            let leftPoints = states[lhs.id]?.totalPoints ?? 0
            let rightPoints = states[rhs.id]?.totalPoints ?? 0
            if leftPoints != rightPoints { return leftPoints < rightPoints }
            return lhs.id < rhs.id
        }
    }

    private func sortedByRecency(_ phrases: [StudyPhrase]) -> [StudyPhrase] {
        phrases.sorted { lhs, rhs in
            let leftAt = states[lhs.id]?.lastReviewedAt ?? .distantPast
            let rightAt = states[rhs.id]?.lastReviewedAt ?? .distantPast
            if leftAt != rightAt { return leftAt < rightAt }
            let leftDue = states[lhs.id]?.nextDueAt ?? .distantPast
            let rightDue = states[rhs.id]?.nextDueAt ?? .distantPast
            if leftDue != rightDue { return leftDue < rightDue }
            return lhs.id < rhs.id
        }
    }
}

// MARK: - Optional AI check for close spoken answers

public enum PhraseAnswerDirection: String, Equatable, Sendable {
    /// Hear Mandarin, answer with the English meaning.
    case listenEnglish
    /// See or hear English, answer in Mandarin.
    case speakMandarin
}

public struct PhraseAIGrade: Equatable, Sendable {
    public var isCorrect: Bool
    public var feedback: String
    public var missingParts: [String]
    public var extraParts: [String]

    public init(
        isCorrect: Bool,
        feedback: String = "",
        missingParts: [String] = [],
        extraParts: [String] = []
    ) {
        self.isCorrect = isCorrect
        self.feedback = feedback
        self.missingParts = missingParts
        self.extraParts = extraParts
    }
}

/// Builds and parses the optional AI check for spoken review answers. Audio
/// never leaves the device: only the recognized text and the target phrase are
/// sent. The AI can also name the parts the learner missed or got wrong.
public enum PhraseAIGrader {
    public static func request(phrase: StudyPhrase, transcript: String) -> ChatRequest {
        request(phrase: phrase, transcript: transcript, direction: .speakMandarin, showsHanzi: true)
    }

    public static func request(
        phrase: StudyPhrase,
        transcript: String,
        direction: PhraseAnswerDirection,
        showsHanzi: Bool
    ) -> ChatRequest {
        let system: String
        switch direction {
        case .listenEnglish:
            system = """
            You are a strict but fair Mandarin listening coach.
            The learner heard a Mandarin phrase and answered with its English meaning. Speech recognition turned the audio into the transcript below.
            Target Mandarin: \(phrase.hanzi)
            Target pinyin: \(phrase.pinyin)
            Expected English meaning: \(phrase.english)
            Speech recognition transcript: \(transcript)

            The learner must give the full English meaning. A partial answer is not correct. Accept small wording differences that keep the same meaning, and accept close speech-recognition slips. Reject a different meaning, missing key ideas, or an unrelated answer.
            List missing key English words or ideas in "missing". List extra or wrong English words in "wrong". Keep both lists short (one to four items).
            Write feedback in English. Never use Chinese characters in your answer.
            Output ONLY valid JSON, no markdown, exactly this shape:
            {"correct":false,"feedback":"one short sentence in English, at most 14 words","missing":["key idea"],"wrong":["wrong word"]}
            """
        case .speakMandarin:
            let scriptRule = showsHanzi
                ? "List missing parts in pinyin or Hanzi. List extra or wrong parts in pinyin or Hanzi."
                : "Never use Chinese characters. List missing parts in pinyin with tone marks. List extra or wrong parts in pinyin with tone marks."
            system = """
            You are a strict but fair Mandarin speaking coach.
            The learner saw or heard an English meaning and said a Mandarin phrase. Speech recognition turned the audio into the transcript below.
            Target Mandarin: \(phrase.hanzi)
            Target pinyin: \(phrase.pinyin)
            Expected English meaning: \(phrase.english)
            Speech recognition transcript: \(transcript)

            The learner must say the full Mandarin phrase. A partial answer is not correct. Accept small speech-recognition slips that keep the same words. Reject a different meaning, missing key words, or an unrelated phrase.
            \(scriptRule)
            Write feedback in English, at most 14 words.
            Output ONLY valid JSON, no markdown, exactly this shape:
            {"correct":false,"feedback":"one short sentence in English","missing":["pinyin part"],"wrong":["pinyin part"]}
            """
        }
        return ChatRequest(
            system: system,
            messages: [ChatMessage(role: .user, text: "Check this spoken answer and name the missing or wrong parts.")],
            maxTokens: 180,
            temperature: 0,
            wantsJSON: true
        )
    }

    public static func parse(_ raw: String) -> PhraseAIGrade? {
        guard let json = ReplyValidator.extractJSON(from: raw),
              let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        let correct: Bool
        if let value = object["correct"] as? Bool {
            correct = value
        } else if let value = object["correct"] as? NSNumber {
            correct = value.boolValue
        } else if let verdict = object["verdict"] as? String {
            let lowered = verdict.lowercased()
            correct = lowered == "correct" || lowered == "yes" || lowered == "true"
        } else {
            return nil
        }
        let feedback = (object["feedback"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let missing = stringList(from: object["missing"])
        let wrong = stringList(from: object["wrong"] ?? object["extra"])
        return PhraseAIGrade(isCorrect: correct, feedback: feedback, missingParts: missing, extraParts: wrong)
    }

    private static func stringList(from value: Any?) -> [String] {
        guard let array = value as? [Any] else { return [] }
        return array
            .compactMap { $0 as? String }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .prefix(6)
            .map { $0 }
    }
}
