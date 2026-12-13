import XCTest
@testable import MandarinCore

final class KnownWordsTests: XCTestCase {
    func testPercentKnown() {
        XCTAssertEqual(KnownWords.percentKnown(lemmaIDs: [], known: []), 1)
        XCTAssertEqual(KnownWords.percentKnown(lemmaIDs: [1, 2, 3], known: [1, 2]), 2.0 / 3.0, accuracy: 0.0001)
        XCTAssertEqual(KnownWords.percentKnown(lemmaIDs: [1, 2], known: [1, 2]), 1)
        XCTAssertEqual(KnownWords.percentKnown(lemmaIDs: [1, 2], known: [], properNounIDs: [1, 2]), 1)
        XCTAssertEqual(KnownWords.percentKnown(lemmaIDs: [1, 2, 3], known: [1], properNounIDs: [3]), 0.5)
    }

    func testBands() {
        XCTAssertEqual(KnownWords.band(for: 0.79), .hard)
        XCTAssertEqual(KnownWords.band(for: 0.80), .stretch)
        XCTAssertEqual(KnownWords.band(for: 0.899), .stretch)
        XCTAssertEqual(KnownWords.band(for: 0.90), .sweetSpot)
        XCTAssertEqual(KnownWords.band(for: 0.97), .sweetSpot)
        XCTAssertEqual(KnownWords.band(for: 0.971), .easy)
    }

    func testNewLemmaCount() {
        XCTAssertEqual(KnownWords.newLemmaCount(lemmaIDs: [1, 2, 3], known: [1], properNounIDs: [2]), 1)
    }
}

final class FeedRankerTests: XCTestCase {
    func testSweetSpotTopsTheFeed() {
        let sweet = FeedCandidate(clipID: "sweet", percentKnown: 0.93, newWords: 3, seenCount: 0, topicAffinity: 1)
        let hard = FeedCandidate(clipID: "hard", percentKnown: 0.40, newWords: 12, seenCount: 0, topicAffinity: 0.2)
        let easy = FeedCandidate(clipID: "easy", percentKnown: 1.0, newWords: 0, seenCount: 0, topicAffinity: 0.5)
        let ranked = FeedRanker.rank([hard, easy, sweet], limit: 3, seed: 7)
        XCTAssertEqual(ranked.map(\.clipID), ["sweet", "easy", "hard"])
    }

    func testWatchedTwiceIsPenalized() {
        let fresh = FeedCandidate(clipID: "fresh", percentKnown: 0.9, newWords: 3, seenCount: 0)
        let seen = FeedCandidate(clipID: "seen", percentKnown: 0.9, newWords: 3, seenCount: 2)
        XCTAssertGreaterThan(FeedRanker.score(fresh), FeedRanker.score(seen))
        XCTAssertEqual(FeedRanker.score(fresh) - FeedRanker.score(seen), 1.8, accuracy: 0.0001)
    }

    func testNewWordFit() {
        XCTAssertEqual(FeedRanker.fit(forNewWords: 3), 1)
        XCTAssertLessThan(FeedRanker.fit(forNewWords: 0), FeedRanker.fit(forNewWords: 3))
        XCTAssertLessThan(FeedRanker.fit(forNewWords: 9), FeedRanker.fit(forNewWords: 6))
    }

    func testDeterministicTieBreak() {
        let a = FeedCandidate(clipID: "clip_a", percentKnown: 0.91, newWords: 3)
        let b = FeedCandidate(clipID: "clip_b", percentKnown: 0.91, newWords: 3)
        let first = FeedRanker.rank([a, b], limit: 2, seed: 42).map(\.clipID)
        let second = FeedRanker.rank([b, a], limit: 2, seed: 42).map(\.clipID)
        XCTAssertEqual(first, second)
    }

    func testLimit() {
        let candidates = (0..<10).map { FeedCandidate(clipID: "c\($0)") }
        XCTAssertEqual(FeedRanker.rank(candidates, limit: 3).count, 3)
        XCTAssertTrue(FeedRanker.rank(candidates, limit: 0).isEmpty)
    }
}

final class SchedulerTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)
    private let scheduler = SimpleScheduler()

    func testLearningSteps() {
        let card = CardState.new(due: now)
        let again = scheduler.next(card: card, rating: .again, now: now)
        let hard = scheduler.next(card: card, rating: .hard, now: now)
        let good = scheduler.next(card: card, rating: .good, now: now)
        let easy = scheduler.next(card: card, rating: .easy, now: now)

        XCTAssertEqual(again.due.timeIntervalSince(now), 10 * 60, accuracy: 1)
        XCTAssertEqual(hard.due.timeIntervalSince(now), 1 * 24 * 60 * 60, accuracy: 1)
        XCTAssertEqual(good.due.timeIntervalSince(now), 3 * 24 * 60 * 60, accuracy: 1)
        XCTAssertEqual(easy.due.timeIntervalSince(now), 4 * 24 * 60 * 60, accuracy: 1)
        XCTAssertEqual(again.lapses, 1)
        XCTAssertEqual(good.phase, .review)
    }

    func testReviewIntervalUsesEase() {
        let card = CardState(phase: .review, due: now, intervalDays: 10, ease: 2.5, reps: 4, lapses: 0)
        let next = scheduler.next(card: card, rating: .good, now: now)
        XCTAssertEqual(next.intervalDays, 25, accuracy: 0.01)
        XCTAssertEqual(next.reps, 5)
    }

    func testEaseIsClamped() {
        let card = CardState(phase: .review, due: now, intervalDays: 10, ease: 1.3, reps: 4, lapses: 4)
        let next = scheduler.next(card: card, rating: .again, now: now)
        XCTAssertEqual(next.ease, 1.3, accuracy: 0.0001)
        XCTAssertEqual(next.phase, .relearning)
    }

    func testPreviewIsOrdered() {
        let card = CardState.new(due: now)
        let preview = scheduler.preview(card: card, now: now)
        XCTAssertEqual(preview.count, 4)
        XCTAssertLessThan(preview[.again] ?? now, preview[.hard] ?? now)
        XCTAssertLessThan(preview[.hard] ?? now, preview[.good] ?? now)
        XCTAssertLessThan(preview[.good] ?? now, preview[.easy] ?? now)
    }
}

final class ClozeTests: XCTestCase {
    private var lemmas: [Int: Lemma] {
        [
            1: Lemma(id: 1, hanzi: "我", pinyin: "wǒ", pos: "pron", hsk: 1, freq: 1),
            2: Lemma(id: 2, hanzi: "吃", pinyin: "chī", pos: "verb", hsk: 1, freq: 2),
            3: Lemma(id: 3, hanzi: "面条", pinyin: "miàntiáo", pos: "noun", hsk: 1, freq: 5),
            4: Lemma(id: 4, hanzi: "想", pinyin: "xiǎng", pos: "verb", hsk: 1, freq: 3),
            5: Lemma(id: 5, hanzi: "喝", pinyin: "hē", pos: "verb", hsk: 1, freq: 6),
            6: Lemma(id: 6, hanzi: "要", pinyin: "yào", pos: "verb", hsk: 1, freq: 4),
            7: Lemma(id: 7, hanzi: "米饭", pinyin: "mǐfàn", pos: "noun", hsk: 1, freq: 7),
            8: Lemma(id: 8, hanzi: "水", pinyin: "shuǐ", pos: "noun", hsk: 1, freq: 8),
            9: Lemma(id: 9, hanzi: "茶", pinyin: "chá", pos: "noun", hsk: 1, freq: 9),
            10: Lemma(id: 10, hanzi: "你", pinyin: "nǐ", pos: "pron", hsk: 1, freq: 10),
            11: Lemma(id: 11, hanzi: "他", pinyin: "tā", pos: "pron", hsk: 1, freq: 11),
        ]
    }

    private var line: ClipLine {
        ClipLine(
            id: "line1", idx: 0, startMs: 0, endMs: 2000, hanzi: "我想吃面条。", pinyin: "wǒ xiǎng chī miàntiáo.",
            tokens: [
                Token(surface: "我", pinyin: "wǒ", lemmaID: 1),
                Token(surface: "想", pinyin: "xiǎng", lemmaID: 4),
                Token(surface: "吃", pinyin: "chī", lemmaID: 2),
                Token(surface: "面条", pinyin: "miàntiáo", lemmaID: 3),
                Token(surface: "。", pinyin: "", lemmaID: nil),
            ]
        )
    }

    func testBuildIsDeterministicForASeed() throws {
        var firstRNG = SeededRandom(seed: 42)
        var secondRNG = SeededRandom(seed: 42)
        let first = ClozeBuilder.build(line: line, lemmas: lemmas, rng: &firstRNG)
        let second = ClozeBuilder.build(line: line, lemmas: lemmas, rng: &secondRNG)
        XCTAssertEqual(first, second)
        let question = try XCTUnwrap(first)
        XCTAssertEqual(question.options.count, 4)
        XCTAssertTrue(question.prompt.contains("___"))
        XCTAssertEqual(Set(question.options.map(\.id)).count, 4)
        XCTAssertTrue(question.options.contains(question.answer))
        XCTAssertFalse(question.answer.hanzi.isEmpty)
    }

    func testNoContentWordReturnsNil() {
        let punctuationOnly = ClipLine(
            id: "p", idx: 0, startMs: 0, endMs: 100, hanzi: "。",
            tokens: [Token(surface: "。", lemmaID: nil)]
        )
        var rng = SeededRandom(seed: 1)
        XCTAssertNil(ClozeBuilder.build(line: punctuationOnly, lemmas: lemmas, rng: &rng))
    }
}

final class PlacementTests: XCTestCase {
    func testAdaptiveLevelMoves() {
        var session = PlacementSession()
        let first = session.nextItem()
        XCTAssertEqual(first?.hsk, 2)
        XCTAssertEqual(session.currentLevel, 2)
        if let item = first { session.record(item: item, correct: true) }
        XCTAssertEqual(session.currentLevel, 3)
        if let item = session.nextItem() { session.record(item: item, correct: false) }
        XCTAssertEqual(session.currentLevel, 2)
    }

    func testAllCorrectEstimatesFour() {
        var session = PlacementSession()
        while let item = session.nextItem() {
            session.record(item: item, correct: true)
        }
        XCTAssertEqual(session.answeredCount, 10)
        XCTAssertEqual(session.estimatedLevel, 4)
        XCTAssertTrue(session.nextItem() == nil)
    }

    func testAllWrongEstimatesOne() {
        var session = PlacementSession()
        while let item = session.nextItem() {
            session.record(item: item, correct: false)
        }
        XCTAssertEqual(session.estimatedLevel, 1)
    }

    func testSeederUsesLevelAndFrequency() {
        let lemmas = (1...20).map { index in
            Lemma(id: index, hanzi: "字\(index)", hsk: index <= 10 ? 1 : 2, freq: index)
        }
        let known = PlacementSeeder.initialKnownIDs(estimatedLevel: 1, lemmas: lemmas, frequencyLimit: 15)
        XCTAssertEqual(known, Set(1...10))
    }
}

final class LessonRunnerTests: XCTestCase {
    private var lesson: Lesson {
        Lesson(
            id: "l1", unitID: "u1", title: "Test",
            steps: [
                LessonStep(type: "watch", payload: ["clipId": .string("clip_0001")]),
                LessonStep(type: "futureStep"),
                LessonStep(type: "recap"),
            ]
        )
    }

    func testSkipsUnknownStepsAndFinishes() {
        var state = LessonRunner.initialState(lessonID: "l1")
        XCTAssertEqual(LessonRunner.currentStep(lesson, state: state)?.type, "watch")
        let next = LessonRunner.advance(lesson, state: &state)
        XCTAssertEqual(next?.type, "recap")
        XCTAssertEqual(state.skippedTypes, ["futureStep"])
        XCTAssertNil(LessonRunner.advance(lesson, state: &state))
        XCTAssertTrue(state.isFinished)
        XCTAssertEqual(LessonRunner.completionRatio(lesson, state: state), 1, accuracy: 0.0001)
    }

    func testUnsupportedOnlyLessonFinishesImmediately() {
        let onlyFuture = Lesson(id: "l2", unitID: "u1", title: "Future", steps: [LessonStep(type: "hologram")])
        var state = LessonRunner.initialState(lessonID: "l2")
        XCTAssertNil(LessonRunner.advance(onlyFuture, state: &state))
        XCTAssertTrue(state.isFinished)
        XCTAssertEqual(LessonRunner.completionRatio(onlyFuture, state: state), 1, accuracy: 0.0001)
    }
}

final class StreakTests: XCTestCase {
    private func calendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York") ?? TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }

    func testCurrentStreakIncludesToday() {
        let cal = calendar()
        let today = Date(timeIntervalSince1970: 1_735_000_000)
        let yesterday = cal.date(byAdding: .day, value: -1, to: today) ?? today
        let twoDays = cal.date(byAdding: .day, value: -2, to: today) ?? today
        let days = Set([Streak.dayKey(for: today, calendar: cal),
                        Streak.dayKey(for: yesterday, calendar: cal),
                        Streak.dayKey(for: twoDays, calendar: cal)])
        XCTAssertEqual(Streak.currentStreak(activeDays: days, today: today, calendar: cal), 3)
    }

    func testStreakSurvivesUntilTomorrow() {
        let cal = calendar()
        let today = Date(timeIntervalSince1970: 1_735_000_000)
        let yesterday = cal.date(byAdding: .day, value: -1, to: today) ?? today
        let days = Set([Streak.dayKey(for: yesterday, calendar: cal)])
        XCTAssertEqual(Streak.currentStreak(activeDays: days, today: today, calendar: cal), 1)
        XCTAssertEqual(Streak.currentStreak(activeDays: [], today: today, calendar: cal), 0)
    }

    func testFreezeBridgesOneMissedDay() {
        let cal = calendar()
        let today = Date(timeIntervalSince1970: 1_735_000_000)
        let minus1 = cal.date(byAdding: .day, value: -1, to: today) ?? today
        let minus3 = cal.date(byAdding: .day, value: -3, to: today) ?? today
        let days = Set([Streak.dayKey(for: minus1, calendar: cal), Streak.dayKey(for: minus3, calendar: cal)])
        XCTAssertEqual(Streak.currentStreak(activeDays: days, today: today, calendar: cal, freezes: 1), 2)
        XCTAssertEqual(Streak.currentStreak(activeDays: days, today: today, calendar: cal, freezes: 0), 1)
    }

    func testDSTDaysStayContiguous() {
        var cal = calendar()
        var components = DateComponents()
        components.year = 2025
        components.month = 3
        components.day = 8
        components.hour = 12
        guard let start = cal.date(from: components) else {
            XCTFail("Could not build a date")
            return
        }
        let days = (0..<4).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
        let keys = Set(days.map { Streak.dayKey(for: $0, calendar: cal) })
        XCTAssertEqual(Streak.currentStreak(activeDays: keys, today: days[3], calendar: cal), 4)
        XCTAssertEqual(keys.count, 4)
        cal.timeZone = TimeZone(identifier: "America/New_York") ?? cal.timeZone
    }
}

final class HSKEstimatorTests: XCTestCase {
    func testEstimateNeedsCoverage() {
        var lemmas: [Lemma] = []
        for index in 0..<10 {
            lemmas.append(Lemma(id: index + 1, hanzi: "甲\(index)", hsk: 1, freq: index + 1))
        }
        for index in 0..<10 {
            lemmas.append(Lemma(id: index + 101, hanzi: "乙\(index)", hsk: 2, freq: index + 20))
        }
        let allLevelOne = Set(1...10)
        XCTAssertEqual(HSKEstimator.estimatedLevel(knownIDs: allLevelOne, lemmas: lemmas), 1)
        XCTAssertEqual(HSKEstimator.coverage(knownIDs: allLevelOne, lemmas: lemmas, level: 2), 0, accuracy: 0.0001)
    }
}

final class RolePlayMatcherTests: XCTestCase {
    private let segmenter = LexiconSegmenter(lexicon: ["我", "想", "吃", "面条", "你好", "你", "好"])

    private var node: RolePlayNode {
        RolePlayNode(
            npc: RolePlayNPC(hanzi: "你想吃什么？"),
            expect: [RolePlayExpectation(id: "e1", accept: ["我想吃面条", "面条"], next: "n2")],
            hints: ["Try: 我想吃面条"],
            fallbackNext: "n1"
        )
    }

    func testShortAnswerIsAccepted() {
        let result = RolePlayMatcher.match(input: "面条", node: node, segmenter: segmenter)
        XCTAssertEqual(result.outcome, .accepted)
        XCTAssertEqual(result.expectationID, "e1")
        XCTAssertEqual(result.next, "n2")
    }

    func testWordOrderIsFree() {
        let result = RolePlayMatcher.match(input: "面条我想吃", node: node, segmenter: segmenter)
        XCTAssertEqual(result.outcome, .accepted)
    }

    func testNegationIsNotAccepted() {
        let result = RolePlayMatcher.match(input: "我不想吃面条", node: node, segmenter: segmenter)
        XCTAssertEqual(result.outcome, .hint)
    }

    func testParticlesAreIgnored() {
        let result = RolePlayMatcher.match(input: "我想吃面条吧", node: node, segmenter: segmenter)
        XCTAssertEqual(result.outcome, .accepted)
    }

    func testUnrelatedAnswerFallsBack() {
        let result = RolePlayMatcher.match(input: "你好", node: node, segmenter: segmenter)
        XCTAssertEqual(result.outcome, .fallback)
    }

    func testScriptedSessionAdvancesAndFinishes() {
        let rolePlay = RolePlay(
            id: "rp", title: "Test", start: "n1",
            nodes: [
                "n1": RolePlayNode(
                    npc: RolePlayNPC(hanzi: "你想吃什么？"),
                    expect: [RolePlayExpectation(id: "e1", accept: ["面条"], next: "n2")],
                    hints: ["说：面条"], fallbackNext: "n1"
                ),
                "n2": RolePlayNode(npc: RolePlayNPC(hanzi: "好的。"), expect: [], fallbackNext: "n2"),
            ]
        )
        var session = ScriptedSession(rolePlay: rolePlay)
        XCTAssertNotNil(session.start())
        XCTAssertEqual(session.turns.count, 1)
        let result = session.submit("面条")
        XCTAssertEqual(result.outcome, .accepted)
        XCTAssertTrue(result.finished)
        XCTAssertEqual(result.npcReply?.text, "好的。")
    }
}
