import XCTest
@testable import MandarinCore

final class PhraseMasteryTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    func testPhraseNeedsBothDirectionsToMaster() {
        var state = PhraseMasteryState(phraseID: "p1", introducedAt: now)
        for _ in 0..<3 {
            state.apply(kind: .listenSpeak, correct: true, now: now)
        }
        XCTAssertEqual(state.meaningMastery, 3)
        XCTAssertEqual(state.productionMastery, 0)
        XCTAssertFalse(state.isMastered)
        XCTAssertEqual(state.totalPoints, 3)

        for _ in 0..<3 {
            state.apply(kind: .produceSpeak, correct: true, now: now)
        }
        XCTAssertTrue(state.isMastered)
        XCTAssertTrue(state.isMastered(for: .mixed))
        XCTAssertTrue(state.isMastered(for: .listen))
        XCTAssertTrue(state.isMastered(for: .speak))
        XCTAssertEqual(state.totalPoints, 6)
        XCTAssertEqual(state.maintenanceReviews, 1)
        let firstDue = state.nextDueAt ?? now
        XCTAssertEqual(firstDue.timeIntervalSince(now), 24 * 60 * 60, accuracy: 1)

        let before = state
        state.apply(kind: .produceSpeak, correct: false, now: now)
        XCTAssertFalse(state.isMastered)
        XCTAssertEqual(state.productionMastery, 2)
        XCTAssertLessThan(state.totalPoints, before.totalPoints)
        XCTAssertEqual(state.maintenanceReviews, 0)
        XCTAssertLessThan(state.nextDueAt ?? now, firstDue)
    }

    func testMasteredKeepUpIntervalGrows() {
        var state = PhraseMasteryState(phraseID: "p1", meaningMastery: 3, productionMastery: 3, introducedAt: now, lastReviewedAt: now, nextDueAt: now)
        state.apply(kind: .listenSpeak, correct: true, now: now)
        XCTAssertTrue(state.isMastered)
        XCTAssertEqual(state.maintenanceReviews, 1)
        XCTAssertEqual(state.nextDueAt?.timeIntervalSince(now) ?? 0, 24 * 60 * 60, accuracy: 1)

        state.apply(kind: .produceSpeak, correct: true, now: now)
        XCTAssertEqual(state.maintenanceReviews, 2)
        XCTAssertEqual(state.nextDueAt?.timeIntervalSince(now) ?? 0, 72 * 60 * 60, accuracy: 1)
        XCTAssertGreaterThan(state.nextDueAt ?? now, now)
    }

    func testMasteryDropsOneStepPerWrongAnswer() {
        var state = PhraseMasteryState(phraseID: "p1", meaningMastery: 2, productionMastery: 2, introducedAt: now)
        state.apply(kind: .listenSpeak, correct: false, now: now)
        XCTAssertEqual(state.meaningMastery, 1)
        XCTAssertEqual(state.productionMastery, 2)
        state.apply(kind: .listenSpeak, correct: false, now: now)
        state.apply(kind: .listenSpeak, correct: false, now: now)
        XCTAssertEqual(state.meaningMastery, 0)
    }
}

final class PhraseAnswerCheckerTests: XCTestCase {
    private let noodles = StudyPhrase(
        id: "p_我要面条",
        hanzi: "我要面条。",
        pinyin: "wǒ yào miàntiáo",
        english: "I want noodles."
    )

    func testEnglishTypingAcceptsSmallWordChanges() {
        XCTAssertTrue(PhraseAnswerChecker.checkEnglish("I want noodles", expected: "I want noodles."))
        XCTAssertTrue(PhraseAnswerChecker.checkEnglish("ok thanks", expected: "Okay, thanks."))
        XCTAssertTrue(PhraseAnswerChecker.checkEnglish("What do you want to eat", expected: "What do you want to eat?"))
    }

    func testEnglishTypingRejectsDifferentMeanings() {
        XCTAssertFalse(PhraseAnswerChecker.checkEnglish("I want rice.", expected: "I want noodles."))
        XCTAssertFalse(PhraseAnswerChecker.checkEnglish("What do you want to drink?", expected: "What do you want to eat?"))
        XCTAssertFalse(PhraseAnswerChecker.checkEnglish("", expected: "I want noodles."))
    }

    func testMandarinSpeechAcceptsExactHanziAndFiller() {
        let exact = PhraseAnswerChecker.checkMandarin(spoken: "我要面条", phrase: noodles)
        XCTAssertTrue(exact.isCorrect)
        XCTAssertEqual(exact.similarity, 1, accuracy: 0.001)

        let withFiller = PhraseAnswerChecker.checkMandarin(spoken: "嗯我要面条", phrase: noodles)
        XCTAssertTrue(withFiller.isCorrect)
        XCTAssertGreaterThan(withFiller.similarity, 0.75)
    }

    func testMandarinTypingAcceptsPinyin() {
        let plain = PhraseAnswerChecker.checkMandarin(spoken: "wo yao miantiao", phrase: noodles)
        XCTAssertTrue(plain.isCorrect)
        let marked = PhraseAnswerChecker.checkMandarin(spoken: "wǒ yào miàntiáo", phrase: noodles)
        XCTAssertTrue(marked.isCorrect)
    }

    func testMandarinSpeechRejectsDifferentPhraseAndEmpty() {
        let wrong = PhraseAnswerChecker.checkMandarin(spoken: "我要喝水", phrase: noodles)
        XCTAssertFalse(wrong.isCorrect)
        XCTAssertLessThan(wrong.similarity, 0.78)
        let empty = PhraseAnswerChecker.checkMandarin(spoken: "   ", phrase: noodles)
        XCTAssertFalse(empty.isCorrect)
        XCTAssertEqual(empty.similarity, 0, accuracy: 0.001)
    }

    func testEnglishReviewNamesMissingAndWrongParts() {
        let partial = PhraseAnswerChecker.reviewEnglish(spoken: "I want", expected: "I want noodles.")
        XCTAssertFalse(partial.isCorrect)
        XCTAssertEqual(partial.gotParts, ["want"])
        XCTAssertEqual(partial.missingParts, ["noodles"])
        XCTAssertTrue(partial.extraParts.isEmpty)

        let wrong = PhraseAnswerChecker.reviewEnglish(spoken: "I want rice", expected: "I want noodles.")
        XCTAssertFalse(wrong.isCorrect)
        XCTAssertEqual(wrong.gotParts, ["want"])
        XCTAssertEqual(wrong.missingParts, ["noodles"])
        XCTAssertEqual(wrong.extraParts, ["rice"])

        let full = PhraseAnswerChecker.reviewEnglish(spoken: "I want noodles", expected: "I want noodles.")
        XCTAssertTrue(full.isCorrect)
        XCTAssertTrue(full.missingParts.isEmpty)
    }

    func testMandarinReviewNamesMissingPinyinAndHanziParts() {
        let partialPinyin = PhraseAnswerChecker.reviewMandarin(spoken: "wo yao", phrase: noodles)
        XCTAssertFalse(partialPinyin.isCorrect)
        XCTAssertEqual(partialPinyin.gotParts, ["wǒ", "yào"])
        XCTAssertEqual(partialPinyin.missingParts, ["miàntiáo"])

        let partialHanzi = PhraseAnswerChecker.reviewMandarin(spoken: "我要", phrase: noodles)
        XCTAssertFalse(partialHanzi.isCorrect)
        XCTAssertEqual(partialHanzi.gotParts, ["我", "要"])
        XCTAssertEqual(partialHanzi.missingParts, ["面", "条"])

        let full = PhraseAnswerChecker.reviewMandarin(spoken: "我要面条", phrase: noodles)
        XCTAssertTrue(full.isCorrect)
        XCTAssertTrue(full.missingParts.isEmpty)
        XCTAssertTrue(full.extraParts.isEmpty)
    }
}

final class PhraseQuizSessionTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    private func phrase(_ index: Int) -> StudyPhrase {
        StudyPhrase(
            id: "p\(index)",
            hanzi: "句子\(index)",
            pinyin: "jùzi \(index)",
            english: "Sentence number \(index)",
            sourceTitle: "Test"
        )
    }

    func testQuestionsAskLearnerToSpeak() throws {
        let phrases = (1...5).map { phrase($0) }
        let session = try XCTUnwrap(PhraseQuizSession(
            phrases: phrases,
            configuration: .init(practiceMode: .listen, maxQuestions: 10),
            now: now,
            seed: 4
        ))
        let question = try XCTUnwrap(session.current)
        XCTAssertEqual(question.kind, .listenSpeak)
    }

    func testSessionStartsSmallAndAddsNewPhraseAfterMastery() throws {
        let phrases = (1...8).map { phrase($0) }
        var session = try XCTUnwrap(PhraseQuizSession(
            phrases: phrases,
            configuration: .init(practiceMode: .mixed, maxQuestions: 40, newPhrasesPerSession: 3, activeLimit: 6),
            now: now,
            seed: 7
        ))
        XCTAssertEqual(session.activeIDs.count, 2)
        XCTAssertEqual(session.introducedCount, 2)
        XCTAssertEqual(session.current?.phrase.id, "p1")
        XCTAssertEqual(session.current?.kind, .listenSpeak)

        var sawIntroduction = false
        for _ in 0..<16 {
            guard session.current != nil else { break }
            let outcome = session.answer(correct: true, now: now)
            if outcome?.introducedNewPhrase == true {
                sawIntroduction = true
                break
            }
        }
        XCTAssertTrue(sawIntroduction)
        XCTAssertEqual(session.introducedCount, 3)
        XCTAssertEqual(session.newPhrasesStudiedCount, 2)
        XCTAssertEqual(session.activeIDs.count, 3)
        XCTAssertFalse(session.finished)
    }

    func testWrongAnswerComesBackSoonAndLowersMastery() throws {
        let phrases = (1...6).map { phrase($0) }
        var session = try XCTUnwrap(PhraseQuizSession(
            phrases: phrases,
            configuration: .init(practiceMode: .mixed, maxQuestions: 20, newPhrasesPerSession: 3, activeLimit: 4),
            now: now,
            seed: 3
        ))
        let first = try XCTUnwrap(session.current)
        let outcome = try XCTUnwrap(session.answer(correct: false, now: now))
        XCTAssertFalse(outcome.isCorrect)
        XCTAssertEqual(outcome.state.meaningMastery, 0)
        XCTAssertFalse(outcome.state.isMastered)

        var cameBackAt: Int?
        for step in 1...4 {
            guard let question = session.current else { break }
            if question.phrase.id == first.phrase.id {
                cameBackAt = step
                break
            }
            _ = session.answer(correct: true, now: now)
        }
        let returned = try XCTUnwrap(cameBackAt)
        XCTAssertLessThanOrEqual(returned, 3)
    }

    func testMasteredPhraseReturnsForKeepUpInSameSession() throws {
        let phrases = [phrase(1)]
        var session = try XCTUnwrap(PhraseQuizSession(
            phrases: phrases,
            configuration: .init(practiceMode: .mixed, maxQuestions: 30, newPhrasesPerSession: 1, activeLimit: 4),
            now: now,
            seed: 1
        ))
        var becameMastered = false
        for _ in 0..<6 {
            let outcome = try XCTUnwrap(session.answer(correct: true, now: now))
            if outcome.phraseBecameMastered { becameMastered = true }
        }
        XCTAssertTrue(becameMastered)
        XCTAssertFalse(session.finished)

        let keepUp = try XCTUnwrap(session.current)
        XCTAssertEqual(keepUp.phrase.id, "p1")
        XCTAssertTrue(keepUp.isMaintenance)
        XCTAssertEqual(keepUp.kind, .listenSpeak)

        let outcome = try XCTUnwrap(session.answer(correct: true, now: now))
        XCTAssertTrue(outcome.phraseMasteredBefore)
        XCTAssertFalse(outcome.phraseBecameMastered)
        XCTAssertTrue(outcome.state.isMastered)
        XCTAssertGreaterThan(outcome.state.nextDueAt ?? now, now.addingTimeInterval(2 * 24 * 60 * 60))
    }

    func testMasteredPhrasesAreChosenWhenNothingIsDue() throws {
        let phrases = (1...3).map { phrase($0) }
        var states: [String: PhraseMasteryState] = [:]
        for phrase in phrases {
            states[phrase.id] = PhraseMasteryState(
                phraseID: phrase.id,
                meaningMastery: 3,
                productionMastery: 3,
                introducedAt: now.addingTimeInterval(-100_000),
                lastReviewedAt: now.addingTimeInterval(-5_000),
                nextDueAt: now.addingTimeInterval(200_000)
            )
        }
        let session = try XCTUnwrap(PhraseQuizSession(
            phrases: phrases,
            states: states,
            configuration: .init(practiceMode: .mixed, maxQuestions: 10, newPhrasesPerSession: 3, activeLimit: 6),
            now: now,
            seed: 2
        ))
        XCTAssertFalse(session.finished)
        XCTAssertEqual(session.activeIDs.count, 2)
        XCTAssertEqual(session.introducedCount, 0)
        let question = try XCTUnwrap(session.current)
        XCTAssertTrue(question.isMaintenance)
        XCTAssertTrue(phrases.map(\.id).contains(question.phrase.id))
    }

    func testMasteredPhraseReturnsEvenWithUnmasteredPhrasesActive() throws {
        let phrases = (1...6).map { phrase($0) }
        var states: [String: PhraseMasteryState] = [:]
        states["p1"] = PhraseMasteryState(
            phraseID: "p1",
            meaningMastery: 3,
            productionMastery: 3,
            introducedAt: now.addingTimeInterval(-100_000),
            lastReviewedAt: now.addingTimeInterval(-50_000),
            nextDueAt: now.addingTimeInterval(-60)
        )
        for index in 2...6 {
            states["p\(index)"] = PhraseMasteryState(
                phraseID: "p\(index)",
                meaningMastery: 1,
                productionMastery: 1,
                introducedAt: now.addingTimeInterval(-80_000),
                lastReviewedAt: now.addingTimeInterval(-60_000),
                nextDueAt: now.addingTimeInterval(-60),
                lastQuestionKind: .listenSpeak
            )
        }
        var session = try XCTUnwrap(PhraseQuizSession(
            phrases: phrases,
            states: states,
            configuration: .init(practiceMode: .mixed, maxQuestions: 20, newPhrasesPerSession: 3, activeLimit: 6),
            now: now,
            seed: 9
        ))
        XCTAssertNotEqual(session.current?.phrase.id, "p1")
        var seen: [String] = []
        for _ in 0..<3 {
            guard let question = session.current else { break }
            seen.append(question.phrase.id)
            if question.phrase.id == "p1" {
                XCTAssertTrue(question.isMaintenance)
                break
            }
            _ = session.answer(correct: true, now: now)
        }
        XCTAssertTrue(seen.contains("p1"))
    }

    func testFocusModesAskOnlyOneDirection() throws {
        let phrases = (1...4).map { phrase($0) }
        var listen = try XCTUnwrap(PhraseQuizSession(
            phrases: phrases,
            configuration: .init(practiceMode: .listen, maxQuestions: 12, newPhrasesPerSession: 2),
            now: now,
            seed: 5
        ))
        for _ in 0..<8 {
            let question = try XCTUnwrap(listen.current)
            XCTAssertEqual(question.kind, .listenSpeak)
            _ = listen.answer(correct: true, now: now)
        }

        var speak = try XCTUnwrap(PhraseQuizSession(
            phrases: phrases,
            configuration: .init(practiceMode: .speak, maxQuestions: 12, newPhrasesPerSession: 2),
            now: now,
            seed: 5
        ))
        for _ in 0..<8 {
            let question = try XCTUnwrap(speak.current)
            XCTAssertEqual(question.kind, .produceSpeak)
            _ = speak.answer(correct: true, now: now)
        }
    }

    func testSessionEndsAtQuestionLimit() throws {
        let phrases = (1...4).map { phrase($0) }
        var session = try XCTUnwrap(PhraseQuizSession(
            phrases: phrases,
            configuration: .init(practiceMode: .mixed, maxQuestions: 3, newPhrasesPerSession: 3),
            now: now,
            seed: 11
        ))
        _ = session.answer(correct: true, now: now)
        _ = session.answer(correct: true, now: now)
        let last = try XCTUnwrap(session.answer(correct: true, now: now))
        XCTAssertTrue(last.finished)
        XCTAssertTrue(session.finished)
        XCTAssertNil(session.current)
        XCTAssertEqual(session.answeredCount, 3)
        XCTAssertNil(session.answer(correct: true, now: now))
    }

    func testEmptyPhraseListReturnsNil() {
        XCTAssertNil(PhraseQuizSession(phrases: []))
    }
}

final class PhraseAIGraderTests: XCTestCase {
    func testRequestCarriesTargetAndTranscript() {
        let phrase = StudyPhrase(id: "p1", hanzi: "我要面条。", pinyin: "wǒ yào miàntiáo", english: "I want noodles.")
        let request = PhraseAIGrader.request(phrase: phrase, transcript: "我要面条")
        XCTAssertTrue(request.system.contains("我要面条。"))
        XCTAssertTrue(request.system.contains("我要面条"))
        XCTAssertTrue(request.system.contains("I want noodles."))
        XCTAssertEqual(request.temperature, 0)
        XCTAssertTrue(request.wantsJSON)
    }

    func testParsesFencedAndPlainJSON() throws {
        let fenced = try XCTUnwrap(PhraseAIGrader.parse("```json\n{\"correct\":true,\"feedback\":\"Small sound slip, same meaning.\"}\n```"))
        XCTAssertTrue(fenced.isCorrect)
        XCTAssertEqual(fenced.feedback, "Small sound slip, same meaning.")

        let plain = try XCTUnwrap(PhraseAIGrader.parse(#"{"correct":false,"feedback":"Different phrase."}"#))
        XCTAssertFalse(plain.isCorrect)
        XCTAssertEqual(plain.feedback, "Different phrase.")
        XCTAssertNil(PhraseAIGrader.parse("not json"))

        let parts = try XCTUnwrap(PhraseAIGrader.parse(#"{"correct":false,"feedback":"Missing the ending.","missing":["noodles", " "],"wrong":["rice"]}"#))
        XCTAssertEqual(parts.missingParts, ["noodles"])
        XCTAssertEqual(parts.extraParts, ["rice"])
    }

    func testListeningRequestAsksForEnglishPartsWithoutHanzi() {
        let phrase = StudyPhrase(id: "p1", hanzi: "我要面条。", pinyin: "wǒ yào miàntiáo", english: "I want noodles.")
        let request = PhraseAIGrader.request(
            phrase: phrase,
            transcript: "I want",
            direction: .listenEnglish,
            showsHanzi: false
        )
        XCTAssertTrue(request.system.contains("English meaning"))
        XCTAssertTrue(request.system.contains("Never use Chinese characters"))
        XCTAssertTrue(request.system.contains("A partial answer is not correct"))
    }
}
