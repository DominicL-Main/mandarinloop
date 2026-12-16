import Foundation
import SwiftData
import MandarinCore

/// The kinds of card the review screen can show.
enum ReviewCardKind: String, Codable, CaseIterable, Sendable {
    case recognize
    case listen
    case produce
    case cloze
    case toneID

    var title: String {
        switch self {
        case .recognize: return "Recognize"
        case .listen: return "Listen"
        case .produce: return "Produce"
        case .cloze: return "Fill the gap"
        case .toneID: return "Tone"
        }
    }

    var symbol: String {
        switch self {
        case .recognize: return "character.book.closed"
        case .listen: return "ear"
        case .produce: return "mouth"
        case .cloze: return "rectangle.and.pencil.and.ellipsis"
        case .toneID: return "waveform"
        }
    }
}

@Model
final class UserProfile {
    @Attribute(.unique) var profileKey: String
    var goalRaw: String
    var level: Int
    var charsetRaw: String
    var dailyMinutes: Int
    var onboardingDone: Bool
    var createdAt: Date

    init(
        profileKey: String = "me",
        goalRaw: String = LearningGoal.general.rawValue,
        level: Int = 1,
        charsetRaw: String = ChineseCharset.simplified.rawValue,
        dailyMinutes: Int = 10,
        onboardingDone: Bool = false,
        createdAt: Date = Date()
    ) {
        self.profileKey = profileKey
        self.goalRaw = goalRaw
        self.level = level
        self.charsetRaw = charsetRaw
        self.dailyMinutes = dailyMinutes
        self.onboardingDone = onboardingDone
        self.createdAt = createdAt
    }

    var goal: LearningGoal { LearningGoal(rawValue: goalRaw) ?? .general }
    var charset: ChineseCharset { ChineseCharset(rawValue: charsetRaw) ?? .simplified }
}

@Model
final class LemmaState {
    @Attribute(.unique) var lemmaID: Int
    var statusRaw: String
    var firstSeen: Date
    var lastSeen: Date
    var exposures: Int
    /// Successful reviews of cards for this lemma. Two make it "known" per the
    /// learning rule, even while its status remains `learning`.
    var successes: Int

    init(
        lemmaID: Int,
        statusRaw: String = LemmaStatus.unknown.rawValue,
        firstSeen: Date = Date(),
        lastSeen: Date = Date(),
        exposures: Int = 0,
        successes: Int = 0
    ) {
        self.lemmaID = lemmaID
        self.statusRaw = statusRaw
        self.firstSeen = firstSeen
        self.lastSeen = lastSeen
        self.exposures = exposures
        self.successes = successes
    }

    var status: LemmaStatus {
        get { LemmaStatus(rawValue: statusRaw) ?? .unknown }
        set { statusRaw = newValue.rawValue }
    }
}

@Model
final class ReviewCard {
    @Attribute(.unique) var id: UUID
    var typeRaw: String
    var lemmaID: Int?
    var lineID: String?
    var clipID: String?
    var startMs: Int
    var endMs: Int
    var front: String
    var back: String
    var due: Date
    var intervalDays: Double
    var ease: Double
    var reps: Int
    var lapses: Int
    var phaseRaw: String
    var lastReview: Date?
    var suspended: Bool
    var createdAt: Date

    init(
        id: UUID = UUID(),
        kind: ReviewCardKind,
        lemmaID: Int? = nil,
        lineID: String? = nil,
        clipID: String? = nil,
        startMs: Int = 0,
        endMs: Int = 0,
        front: String,
        back: String,
        due: Date = Date(),
        intervalDays: Double = 0,
        ease: Double = 2.5,
        reps: Int = 0,
        lapses: Int = 0,
        phaseRaw: String = CardState.Phase.new.rawValue,
        lastReview: Date? = nil,
        suspended: Bool = false,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.typeRaw = kind.rawValue
        self.lemmaID = lemmaID
        self.lineID = lineID
        self.clipID = clipID
        self.startMs = startMs
        self.endMs = endMs
        self.front = front
        self.back = back
        self.due = due
        self.intervalDays = intervalDays
        self.ease = ease
        self.reps = reps
        self.lapses = lapses
        self.phaseRaw = phaseRaw
        self.lastReview = lastReview
        self.suspended = suspended
        self.createdAt = createdAt
    }

    var kind: ReviewCardKind {
        ReviewCardKind(rawValue: typeRaw) ?? .recognize
    }

    var phase: CardState.Phase {
        get { CardState.Phase(rawValue: phaseRaw) ?? .new }
        set { phaseRaw = newValue.rawValue }
    }

    var cardState: CardState {
        CardState(
            phase: phase,
            due: due,
            intervalDays: intervalDays,
            ease: ease,
            reps: reps,
            lapses: lapses
        )
    }

    func apply(_ state: CardState) {
        due = state.due
        intervalDays = state.intervalDays
        ease = state.ease
        reps = state.reps
        lapses = state.lapses
        phase = state.phase
    }
}

@Model
final class PhraseMasteryRecord {
    @Attribute(.unique) var phraseID: String
    var hanzi: String
    var pinyin: String
    var english: String
    var sourceTitle: String
    var clipID: String?
    var lineID: String?
    var meaningMastery: Int
    var productionMastery: Int
    var correctCount: Int
    var wrongCount: Int
    var maintenanceReviews: Int
    var introducedAt: Date
    var lastReviewedAt: Date?
    var nextDueAt: Date?
    var lastQuestionKindRaw: String?

    init(phrase: StudyPhrase, state: PhraseMasteryState) {
        self.phraseID = phrase.id
        self.hanzi = phrase.hanzi
        self.pinyin = phrase.pinyin
        self.english = phrase.english
        self.sourceTitle = phrase.sourceTitle
        self.clipID = phrase.clipID
        self.lineID = phrase.lineID
        self.meaningMastery = state.meaningMastery
        self.productionMastery = state.productionMastery
        self.correctCount = state.correctCount
        self.wrongCount = state.wrongCount
        self.maintenanceReviews = state.maintenanceReviews
        self.introducedAt = state.introducedAt
        self.lastReviewedAt = state.lastReviewedAt
        self.nextDueAt = state.nextDueAt
        self.lastQuestionKindRaw = state.lastQuestionKind?.rawValue
    }

    var state: PhraseMasteryState {
        PhraseMasteryState(
            phraseID: phraseID,
            meaningMastery: meaningMastery,
            productionMastery: productionMastery,
            correctCount: correctCount,
            wrongCount: wrongCount,
            maintenanceReviews: maintenanceReviews,
            introducedAt: introducedAt,
            lastReviewedAt: lastReviewedAt,
            nextDueAt: nextDueAt,
            lastQuestionKind: lastQuestionKindRaw.flatMap { PhraseQuestionKind(rawValue: $0) }
        )
    }

    func apply(_ state: PhraseMasteryState, phrase: StudyPhrase? = nil) {
        if let phrase = phrase {
            hanzi = phrase.hanzi
            pinyin = phrase.pinyin
            english = phrase.english
            sourceTitle = phrase.sourceTitle
            clipID = phrase.clipID
            lineID = phrase.lineID
        }
        meaningMastery = state.meaningMastery
        productionMastery = state.productionMastery
        correctCount = state.correctCount
        wrongCount = state.wrongCount
        maintenanceReviews = state.maintenanceReviews
        introducedAt = state.introducedAt
        lastReviewedAt = state.lastReviewedAt
        nextDueAt = state.nextDueAt
        lastQuestionKindRaw = state.lastQuestionKind?.rawValue
    }
}

@Model
final class ReviewLogEntry {
    @Attribute(.unique) var id: UUID
    var cardID: UUID
    var ratingRaw: Int
    var reviewedAt: Date
    var elapsedMs: Int
    var stateBefore: String
    var phaseBefore: String

    init(
        id: UUID = UUID(),
        cardID: UUID,
        rating: Rating,
        reviewedAt: Date = Date(),
        elapsedMs: Int = 0,
        stateBefore: String = "",
        phaseBefore: String = ""
    ) {
        self.id = id
        self.cardID = cardID
        self.ratingRaw = rating.rawValue
        self.reviewedAt = reviewedAt
        self.elapsedMs = elapsedMs
        self.stateBefore = stateBefore
        self.phaseBefore = phaseBefore
    }

    var rating: Rating { Rating(rawValue: ratingRaw) ?? .good }
}

@Model
final class SavedClip {
    @Attribute(.unique) var clipID: String
    var savedAt: Date

    init(clipID: String, savedAt: Date = Date()) {
        self.clipID = clipID
        self.savedAt = savedAt
    }
}

@Model
final class ClipHistory {
    @Attribute(.unique) var clipID: String
    var watchCount: Int
    var lastWatchedAt: Date

    init(clipID: String, watchCount: Int = 0, lastWatchedAt: Date = Date()) {
        self.clipID = clipID
        self.watchCount = watchCount
        self.lastWatchedAt = lastWatchedAt
    }
}

@Model
final class LessonProgress {
    @Attribute(.unique) var lessonID: String
    var stepIndex: Int
    var skippedTypes: String
    var bestScore: Double
    var completedAt: Date?
    var updatedAt: Date

    init(
        lessonID: String,
        stepIndex: Int = 0,
        skippedTypes: String = "",
        bestScore: Double = 0,
        completedAt: Date? = nil,
        updatedAt: Date = Date()
    ) {
        self.lessonID = lessonID
        self.stepIndex = stepIndex
        self.skippedTypes = skippedTypes
        self.bestScore = bestScore
        self.completedAt = completedAt
        self.updatedAt = updatedAt
    }

    var isCompleted: Bool { completedAt != nil }
}

@Model
final class DailyStat {
    @Attribute(.unique) var day: String
    var minutes: Int
    var cardsReviewed: Int
    var wordsSaved: Int
    var spokenLines: Int

    init(
        day: String,
        minutes: Int = 0,
        cardsReviewed: Int = 0,
        wordsSaved: Int = 0,
        spokenLines: Int = 0
    ) {
        self.day = day
        self.minutes = minutes
        self.cardsReviewed = cardsReviewed
        self.wordsSaved = wordsSaved
        self.spokenLines = spokenLines
    }

    var hasActivity: Bool {
        minutes > 0 || cardsReviewed > 0 || wordsSaved > 0 || spokenLines > 0
    }
}

@Model
final class ConversationSession {
    @Attribute(.unique) var id: UUID
    var scenario: String
    var startedAt: Date
    var messagesJSON: String
    var tokensIn: Int
    var tokensOut: Int

    init(
        id: UUID = UUID(),
        scenario: String,
        startedAt: Date = Date(),
        messagesJSON: String = "[]",
        tokensIn: Int = 0,
        tokensOut: Int = 0
    ) {
        self.id = id
        self.scenario = scenario
        self.startedAt = startedAt
        self.messagesJSON = messagesJSON
        self.tokensIn = tokensIn
        self.tokensOut = tokensOut
    }
}
