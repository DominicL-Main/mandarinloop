import Foundation
import Observation
import SwiftData
import MandarinCore

struct WeekSummary: Equatable {
    var minutes: Int = 0
    var cardsReviewed: Int = 0
    var wordsSaved: Int = 0
    var spokenLines: Int = 0
}

struct ForecastPoint: Identifiable, Equatable {
    var day: Date
    var count: Int
    var id: Date { day }
}

/// All local user data. No account, no network, no CloudKit. Mutations bump
/// `revision` so the SwiftUI views that read `revision` refresh.
@MainActor
@Observable
final class UserDataStore {
    let container: ModelContainer
    private(set) var revision: Int = 0
    private(set) var lastError: String?

    private struct UndoRecord {
        var cardID: UUID
        var before: CardState
        var logID: UUID
    }

    private var undoStack: [UndoRecord] = []

    init(container: ModelContainer) {
        self.container = container
    }

    var context: ModelContext { container.mainContext }

    // MARK: - Profile

    func profile() -> UserProfile {
        if let existing = fetchAll(UserProfile.self).first {
            return existing
        }
        let profile = UserProfile()
        context.insert(profile)
        save()
        return profile
    }

    func updateProfile(goal: LearningGoal, level: Int, charset: ChineseCharset, dailyMinutes: Int, onboardingDone: Bool) {
        let profile = profile()
        profile.goalRaw = goal.rawValue
        profile.level = min(max(level, 1), 6)
        profile.charsetRaw = charset.rawValue
        profile.dailyMinutes = dailyMinutes
        profile.onboardingDone = onboardingDone
        save()
    }

    // MARK: - Lemma states

    func lemmaState(for lemmaID: Int) -> LemmaState? {
        fetchAll(LemmaState.self).first { $0.lemmaID == lemmaID }
    }

    func setLemmaStatus(_ status: LemmaStatus, for lemmaID: Int) {
        let state = stateFor(lemmaID)
        state.status = status
        state.lastSeen = Date()
        if status == .known {
            state.successes = max(state.successes, 2)
        }
        save()
    }

    func markKnown(_ lemmaID: Int) {
        setLemmaStatus(.known, for: lemmaID)
    }

    func recordExposure(_ lemmaID: Int) {
        let state = stateFor(lemmaID)
        state.exposures += 1
        state.lastSeen = Date()
        if state.status == .unknown {
            state.status = .seen
        }
        save()
    }

    func primeKnown(_ ids: Set<Int>) {
        for id in ids {
            let state = stateFor(id)
            state.status = .known
            state.successes = max(state.successes, 2)
            state.lastSeen = Date()
        }
        save()
    }

    func knownLemmaIDs() -> Set<Int> {
        var known = Set<Int>()
        for state in fetchAll(LemmaState.self) {
            if state.status == .known {
                known.insert(state.lemmaID)
            } else if state.status == .learning && state.successes >= 2 {
                known.insert(state.lemmaID)
            }
        }
        for card in fetchAll(ReviewCard.self) where card.phase == .review && card.intervalDays >= 7 {
            if let lemmaID = card.lemmaID {
                known.insert(lemmaID)
            }
        }
        return known
    }

    private func stateFor(_ lemmaID: Int) -> LemmaState {
        if let existing = lemmaState(for: lemmaID) { return existing }
        let state = LemmaState(lemmaID: lemmaID)
        context.insert(state)
        return state
    }

    // MARK: - Saved clips and history

    func savedClipIDs() -> Set<String> {
        Set(fetchAll(SavedClip.self).map(\.clipID))
    }

    func isSaved(clipID: String) -> Bool {
        fetchAll(SavedClip.self).contains { $0.clipID == clipID }
    }

    @discardableResult
    func toggleSaved(clipID: String) -> Bool {
        if let existing = fetchAll(SavedClip.self).first(where: { $0.clipID == clipID }) {
            context.delete(existing)
            save()
            return false
        }
        context.insert(SavedClip(clipID: clipID))
        save()
        return true
    }

    func watchedCount(clipID: String) -> Int {
        fetchAll(ClipHistory.self).first { $0.clipID == clipID }?.watchCount ?? 0
    }

    func markWatched(clipID: String) {
        let histories = fetchAll(ClipHistory.self)
        if let existing = histories.first(where: { $0.clipID == clipID }) {
            existing.watchCount += 1
            existing.lastWatchedAt = Date()
        } else {
            context.insert(ClipHistory(clipID: clipID, watchCount: 1))
        }
        save()
    }

    // MARK: - Cards

    @discardableResult
    func addCards(
        for lemma: Lemma,
        line: ClipLine? = nil,
        clip: Clip? = nil,
        now: Date = Date()
    ) -> Int {
        guard TextClassifier.isLearnable(lemma.hanzi) else { return 0 }
        let existing = fetchAll(ReviewCard.self).filter { $0.lemmaID == lemma.id }
        let existingKinds = Set(existing.map { $0.kind })
        var created = 0

        for kind in [ReviewCardKind.recognize, .listen, .produce] where !existingKinds.contains(kind) {
            let front: String
            let back: String
            switch kind {
            case .recognize:
                front = lemma.hanzi
                back = "\(lemma.pinyin)\n\(lemma.gloss)"
            case .listen:
                front = "Listen"
                back = "\(lemma.hanzi) · \(lemma.pinyin)\n\(lemma.gloss)"
            case .produce:
                front = lemma.gloss
                back = "\(lemma.hanzi) · \(lemma.pinyin)"
            default:
                front = lemma.hanzi
                back = lemma.gloss
            }
            let card = ReviewCard(
                kind: kind,
                lemmaID: lemma.id,
                lineID: line?.id,
                clipID: clip?.id,
                startMs: line?.startMs ?? 0,
                endMs: line?.endMs ?? 0,
                front: front,
                back: back,
                due: now
            )
            context.insert(card)
            created += 1
        }

        if let line = line, line.tokens.count >= 4, !existingKinds.contains(.cloze) {
            let prompt = Self.clozePrompt(line: line, lemmaID: lemma.id)
            let card = ReviewCard(
                kind: .cloze,
                lemmaID: lemma.id,
                lineID: line.id,
                clipID: clip?.id,
                startMs: line.startMs,
                endMs: line.endMs,
                front: prompt,
                back: "\(lemma.hanzi) · \(lemma.pinyin)\n\(line.en)",
                due: now
            )
            context.insert(card)
            created += 1
        }

        let state = stateFor(lemma.id)
        if state.status == .unknown || state.status == .seen {
            state.status = .learning
        }
        state.lastSeen = now
        if created > 0 {
            let stat = dailyStat(for: now)
            stat.wordsSaved += 1
        }
        save()
        return created
    }

    func deckCards() -> [ReviewCard] {
        fetchAll(ReviewCard.self).sorted { $0.createdAt > $1.createdAt }
    }

    func dueCards(now: Date = Date()) -> [ReviewCard] {
        fetchAll(ReviewCard.self)
            .filter { !$0.suspended && $0.due <= now }
            .sorted { $0.due < $1.due }
    }

    func dueCount(now: Date = Date()) -> Int {
        fetchAll(ReviewCard.self).filter { !$0.suspended && $0.due <= now }.count
    }

    func newCardCount(now: Date = Date()) -> Int {
        fetchAll(ReviewCard.self).filter { $0.reps == 0 && !$0.suspended }.count
    }

    var totalDeckCount: Int {
        fetchAll(ReviewCard.self).count
    }

    func suspend(_ card: ReviewCard) {
        card.suspended.toggle()
        save()
    }

    func deleteCard(_ card: ReviewCard) {
        context.delete(card)
        save()
    }

    @discardableResult
    func review(
        card: ReviewCard,
        rating: Rating,
        scheduler: any Scheduler,
        now: Date = Date(),
        elapsedMs: Int = 0
    ) -> ReviewLogEntry? {
        let before = card.cardState
        let after = scheduler.next(card: before, rating: rating, now: now)
        card.apply(after)
        card.lastReview = now

        let stateJSON = (try? JSONEncoder().encode(before)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
        let log = ReviewLogEntry(
            cardID: card.id,
            rating: rating,
            reviewedAt: now,
            elapsedMs: elapsedMs,
            stateBefore: stateJSON,
            phaseBefore: before.phase.rawValue
        )
        context.insert(log)
        undoStack.append(UndoRecord(cardID: card.id, before: before, logID: log.id))

        if rating == .good || rating == .easy, let lemmaID = card.lemmaID {
            let state = stateFor(lemmaID)
            state.successes += 1
            state.lastSeen = now
        }
        let stat = dailyStat(for: now)
        stat.cardsReviewed += 1
        save()
        return log
    }

    var canUndoLastReview: Bool { !undoStack.isEmpty }

    @discardableResult
    func undoLastReview(now: Date = Date()) -> Bool {
        guard let undo = undoStack.popLast() else { return false }
        guard let card = fetchAll(ReviewCard.self).first(where: { $0.id == undo.cardID }) else {
            return false
        }
        card.apply(undo.before)
        card.lastReview = card.reps > 0 ? now : nil
        if let log = fetchAll(ReviewLogEntry.self).first(where: { $0.id == undo.logID }) {
            context.delete(log)
        }
        let stat = dailyStat(for: now)
        stat.cardsReviewed = max(0, stat.cardsReviewed - 1)
        save()
        return true
    }

    // MARK: - Phrase study

    func phraseStates() -> [String: PhraseMasteryState] {
        var result: [String: PhraseMasteryState] = [:]
        for record in fetchAll(PhraseMasteryRecord.self) {
            result[record.phraseID] = record.state
        }
        return result
    }

    func phraseRecords() -> [PhraseMasteryRecord] {
        fetchAll(PhraseMasteryRecord.self)
    }

    func recordPhraseAnswer(
        phrase: StudyPhrase,
        state: PhraseMasteryState,
        spoken: Bool,
        now: Date = Date()
    ) {
        if let existing = fetchAll(PhraseMasteryRecord.self).first(where: { $0.phraseID == phrase.id }) {
            existing.apply(state, phrase: phrase)
        } else {
            context.insert(PhraseMasteryRecord(phrase: phrase, state: state))
        }
        let stat = dailyStat(for: now)
        stat.cardsReviewed += 1
        if spoken {
            stat.spokenLines += 1
        }
        save()
    }

    func phraseDueCount(now: Date = Date()) -> Int {
        fetchAll(PhraseMasteryRecord.self).filter { record in
            let state = record.state
            guard let due = state.nextDueAt else { return !state.isMastered }
            return due <= now
        }.count
    }

    func phraseProgressSummary(now: Date = Date()) -> PhraseProgressSummary {
        let records = fetchAll(PhraseMasteryRecord.self)
        var summary = PhraseProgressSummary()
        for record in records {
            let state = record.state
            summary.introduced += 1
            if state.isMastered { summary.mastered += 1 }
            if state.meaningMastery >= PhraseMasteryState.masteryTarget { summary.listeningReady += 1 }
            if state.productionMastery >= PhraseMasteryState.masteryTarget { summary.speakingReady += 1 }
            if let due = state.nextDueAt {
                if due <= now { summary.due += 1 }
            } else if !state.isMastered {
                summary.due += 1
            }
        }
        return summary
    }

    /// Accuracy across all phrase answers. Falls back to old word-card review
    /// retention when no phrase answers exist yet.
    func overallRetention() -> Double {
        let records = fetchAll(PhraseMasteryRecord.self)
        let correct = records.reduce(0) { $0 + $1.correctCount }
        let wrong = records.reduce(0) { $0 + $1.wrongCount }
        if correct + wrong > 0 {
            return Double(correct) / Double(correct + wrong)
        }
        return retention()
    }

    func phraseForecast(days: Int = 14, now: Date = Date(), calendar: Calendar = .current) -> [ForecastPoint] {
        let start = calendar.startOfDay(for: now)
        let records = fetchAll(PhraseMasteryRecord.self)
        return (0..<days).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: start) else { return nil }
            let end = calendar.date(byAdding: .day, value: 1, to: day) ?? day
            let count = records.filter { record in
                let due = record.state.nextDueAt ?? now
                if offset == 0 { return due < end }
                return due >= day && due < end
            }.count
            return ForecastPoint(day: day, count: count)
        }
    }

    // MARK: - Daily stats and streaks

    func dailyStat(for date: Date) -> DailyStat {
        let day = Streak.dayKey(for: date)
        if let existing = fetchAll(DailyStat.self).first(where: { $0.day == day }) {
            return existing
        }
        let stat = DailyStat(day: day)
        context.insert(stat)
        return stat
    }

    func addMinutes(_ minutes: Int, on date: Date = Date()) {
        guard minutes > 0 else { return }
        let stat = dailyStat(for: date)
        stat.minutes += minutes
        save()
    }

    func addSpokenLine(on date: Date = Date()) {
        let stat = dailyStat(for: date)
        stat.spokenLines += 1
        save()
    }

    func addWordSaved(on date: Date = Date()) {
        let stat = dailyStat(for: date)
        stat.wordsSaved += 1
        save()
    }

    func todayMinutes(now: Date = Date()) -> Int {
        let day = Streak.dayKey(for: now)
        return fetchAll(DailyStat.self).first { $0.day == day }?.minutes ?? 0
    }

    func activeDayKeys() -> Set<String> {
        Set(fetchAll(DailyStat.self).filter { $0.hasActivity }.map(\.day))
    }

    func currentStreak(now: Date = Date(), calendar: Calendar = .current) -> Int {
        Streak.currentStreak(activeDays: activeDayKeys(), today: now, calendar: calendar, freezes: 1)
    }

    func longestStreak(calendar: Calendar = .current) -> Int {
        Streak.longestStreak(activeDays: activeDayKeys(), calendar: calendar)
    }

    func weeklySummary(now: Date = Date(), calendar: Calendar = .current) -> WeekSummary {
        let stats = fetchAll(DailyStat.self)
        var summary = WeekSummary()
        for offset in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: now) else { continue }
            let key = Streak.dayKey(for: day, calendar: calendar)
            guard let stat = stats.first(where: { $0.day == key }) else { continue }
            summary.minutes += stat.minutes
            summary.cardsReviewed += stat.cardsReviewed
            summary.wordsSaved += stat.wordsSaved
            summary.spokenLines += stat.spokenLines
        }
        return summary
    }

    func forecast(days: Int = 14, now: Date = Date(), calendar: Calendar = .current) -> [ForecastPoint] {
        let start = calendar.startOfDay(for: now)
        let cards = fetchAll(ReviewCard.self).filter { !$0.suspended }
        return (0..<days).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: start) else { return nil }
            let end = calendar.date(byAdding: .day, value: 1, to: day) ?? day
            let count = cards.filter { card in
                if offset == 0 { return card.due < end }
                return card.due >= day && card.due < end
            }.count
            return ForecastPoint(day: day, count: count)
        }
    }

    func retention() -> Double {
        let logs = fetchAll(ReviewLogEntry.self)
        guard !logs.isEmpty else { return 0 }
        let good = logs.filter { $0.rating == .good || $0.rating == .easy }.count
        return Double(good) / Double(logs.count)
    }

    func reviewsToday(now: Date = Date()) -> Int {
        let day = Streak.dayKey(for: now)
        return fetchAll(DailyStat.self).first { $0.day == day }?.cardsReviewed ?? 0
    }

    func wordsSavedToday(now: Date = Date()) -> Int {
        let day = Streak.dayKey(for: now)
        return fetchAll(DailyStat.self).first { $0.day == day }?.wordsSaved ?? 0
    }

    func todaySpokenLines(now: Date = Date()) -> Int {
        let day = Streak.dayKey(for: now)
        return fetchAll(DailyStat.self).first { $0.day == day }?.spokenLines ?? 0
    }

    // MARK: - Lesson progress

    func lessonProgress(lessonID: String) -> LessonProgress? {
        fetchAll(LessonProgress.self).first { $0.lessonID == lessonID }
    }

    func completedLessonIDs() -> Set<String> {
        Set(fetchAll(LessonProgress.self).filter { $0.isCompleted }.map(\.lessonID))
    }

    func saveLessonProgress(
        lessonID: String,
        stepIndex: Int,
        skippedTypes: [String],
        bestScore: Double,
        completed: Bool,
        now: Date = Date()
    ) {
        let progress: LessonProgress
        if let existing = lessonProgress(lessonID: lessonID) {
            progress = existing
        } else {
            progress = LessonProgress(lessonID: lessonID)
            context.insert(progress)
        }
        progress.stepIndex = stepIndex
        progress.skippedTypes = skippedTypes.joined(separator: ",")
        progress.bestScore = max(progress.bestScore, bestScore)
        progress.updatedAt = now
        if completed && progress.completedAt == nil {
            progress.completedAt = now
        }
        save()
    }

    // MARK: - Conversations

    func saveConversation(_ session: ConversationSession) {
        if fetchAll(ConversationSession.self).contains(where: { $0.id == session.id }) {
            save()
            return
        }
        context.insert(session)
        save()
    }

    func conversationSessions() -> [ConversationSession] {
        fetchAll(ConversationSession.self).sorted { $0.startedAt > $1.startedAt }
    }

    // MARK: - Export and reset

    func exportJSON(hidesHanzi: Bool = false) -> Data? {
        let formatter = ISO8601DateFormatter()
        let profileObject: [String: Any] = {
            let profile = profile()
            return [
                "goal": profile.goalRaw,
                "level": profile.level,
                "charset": profile.charsetRaw,
                "daily_minutes": profile.dailyMinutes,
                "onboarding_done": profile.onboardingDone,
                "created_at": formatter.string(from: profile.createdAt),
            ]
        }()
        let lemmaStates: [[String: Any]] = fetchAll(LemmaState.self).map {
            [
                "lemma_id": $0.lemmaID,
                "status": $0.statusRaw,
                "exposures": $0.exposures,
                "successes": $0.successes,
                "first_seen": formatter.string(from: $0.firstSeen),
                "last_seen": formatter.string(from: $0.lastSeen),
            ]
        }
        let cards: [[String: Any]] = fetchAll(ReviewCard.self).map {
            [
                "id": $0.id.uuidString,
                "type": $0.typeRaw,
                "lemma_id": $0.lemmaID.map { $0 as Any } ?? NSNull(),
                "clip_id": $0.clipID.map { $0 as Any } ?? NSNull(),
                "line_id": $0.lineID.map { $0 as Any } ?? NSNull(),
                "front": hidesHanzi ? Self.withoutHanzi($0.front) : $0.front,
                "back": hidesHanzi ? Self.withoutHanzi($0.back) : $0.back,
                "due": formatter.string(from: $0.due),
                "interval_days": $0.intervalDays,
                "ease": $0.ease,
                "reps": $0.reps,
                "lapses": $0.lapses,
                "phase": $0.phaseRaw,
                "suspended": $0.suspended,
            ]
        }
        let phraseProgress: [[String: Any]] = fetchAll(PhraseMasteryRecord.self).map {
            [
                "phrase_id": $0.phraseID,
                "hanzi": hidesHanzi ? "" : $0.hanzi,
                "pinyin": hidesHanzi ? Self.withoutHanzi($0.pinyin) : $0.pinyin,
                "english": hidesHanzi ? Self.withoutHanzi($0.english) : $0.english,
                "source": hidesHanzi ? Self.withoutHanzi($0.sourceTitle) : $0.sourceTitle,
                "meaning_mastery": $0.meaningMastery,
                "production_mastery": $0.productionMastery,
                "correct": $0.correctCount,
                "wrong": $0.wrongCount,
                "maintenance_reviews": $0.maintenanceReviews,
                "introduced_at": formatter.string(from: $0.introducedAt),
                "last_reviewed_at": $0.lastReviewedAt.map { formatter.string(from: $0) } ?? "",
                "next_due_at": $0.nextDueAt.map { formatter.string(from: $0) } ?? "",
            ]
        }
        let logs: [[String: Any]] = fetchAll(ReviewLogEntry.self).map {
            [
                "id": $0.id.uuidString,
                "card_id": $0.cardID.uuidString,
                "rating": $0.ratingRaw,
                "reviewed_at": formatter.string(from: $0.reviewedAt),
                "elapsed_ms": $0.elapsedMs,
                "phase_before": $0.phaseBefore,
            ]
        }
        let saved = fetchAll(SavedClip.self).map { ["clip_id": $0.clipID, "saved_at": formatter.string(from: $0.savedAt)] }
        let lessons: [[String: Any]] = fetchAll(LessonProgress.self).map {
            [
                "lesson_id": $0.lessonID,
                "step_index": $0.stepIndex,
                "best_score": $0.bestScore,
                "completed_at": $0.completedAt.map { formatter.string(from: $0) } ?? "",
            ]
        }
        let stats: [[String: Any]] = fetchAll(DailyStat.self).map {
            [
                "day": $0.day,
                "minutes": $0.minutes,
                "cards_reviewed": $0.cardsReviewed,
                "words_saved": $0.wordsSaved,
                "spoken_lines": $0.spokenLines,
            ]
        }
        let root: [String: Any] = [
            "exported_at": formatter.string(from: Date()),
            "app": "Mandarin Loop",
            "profile": profileObject,
            "lemma_states": lemmaStates,
            "cards": cards,
            "phrase_progress": phraseProgress,
            "reviews": logs,
            "saved_clips": saved,
            "lessons": lessons,
            "daily_stats": stats,
        ]
        return try? JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
    }

    /// Converts Hanzi in exported text to tone-marked pinyin so a Listen and
    /// speak export never contains Chinese characters.
    private static func withoutHanzi(_ text: String) -> String {
        guard TextClassifier.containsHanzi(text) else { return text }
        let converted = text.applyingTransform(.mandarinToLatin, reverse: false) ?? ""
        return TextClassifier.containsHanzi(converted) ? "" : converted
    }

    func deleteAllData() {
        for object in fetchAll(UserProfile.self) { context.delete(object) }
        for object in fetchAll(LemmaState.self) { context.delete(object) }
        for object in fetchAll(ReviewCard.self) { context.delete(object) }
        for object in fetchAll(PhraseMasteryRecord.self) { context.delete(object) }
        for object in fetchAll(ReviewLogEntry.self) { context.delete(object) }
        for object in fetchAll(SavedClip.self) { context.delete(object) }
        for object in fetchAll(ClipHistory.self) { context.delete(object) }
        for object in fetchAll(LessonProgress.self) { context.delete(object) }
        for object in fetchAll(DailyStat.self) { context.delete(object) }
        for object in fetchAll(ConversationSession.self) { context.delete(object) }
        undoStack.removeAll()
        save()
    }

    // MARK: - Helpers

    private func fetchAll<T: PersistentModel>(_ type: T.Type) -> [T] {
        (try? context.fetch(FetchDescriptor<T>())) ?? []
    }

    private func save() {
        do {
            try context.save()
            lastError = nil
        } catch {
            lastError = "Could not save your data. \(error.localizedDescription)"
        }
        revision += 1
    }

    static func clozePrompt(line: ClipLine, lemmaID: Int) -> String {
        line.tokens.map { token in
            if token.lemmaID == lemmaID { return "___" }
            return token.surface
        }.joined(separator: TextClassifier.containsHanzi(line.hanzi) ? "" : " ")
    }
}
