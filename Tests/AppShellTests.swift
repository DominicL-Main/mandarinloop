import XCTest
import SwiftUI
import SwiftData
import MandarinCore
@testable import MandarinLoop

final class AppShellTests: XCTestCase {

    func testTabsAndGoalsAreComplete() {
        XCTAssertEqual(AppTab.allCases.count, 5)
        for tab in AppTab.allCases {
            XCTAssertFalse(tab.title.isEmpty)
            XCTAssertFalse(tab.symbol.isEmpty)
        }
        for goal in LearningGoal.allCases {
            XCTAssertFalse(goal.title.isEmpty)
            XCTAssertFalse(goal.explanation.isEmpty)
        }
        XCTAssertEqual(ChineseCharset.traditional.example, "漢語")
    }

    func testPreferenceDefaults() {
        let preferences = UserPreferences()
        XCTAssertEqual(preferences.level, 1)
        XCTAssertEqual(preferences.dailyMinutes, 10)
        XCTAssertEqual(preferences.charset, .simplified)
        XCTAssertTrue(preferences.toneColors)
        XCTAssertTrue(preferences.showPinyin)
        XCTAssertFalse(preferences.hasCompletedOnboarding)
        XCTAssertEqual(preferences.learningMode, .full)
    }

    func testStudyScriptDefaultsToHanzi() {
        XCTAssertEqual(EnvironmentValues().studyScript, .hanzi)
    }

    func testReviewTextPinyinHasNoHanzi() {
        let lemma = Lemma(id: 1, hanzi: "水", pinyin: "shuǐ", defs: ["water"])
        let line = reviewLine()

        for kind in ReviewCardKind.allCases {
            let face = ReviewText.face(
                kind: kind,
                lemma: lemma,
                lemmaID: lemma.id,
                line: line,
                storedFront: "我要水。",
                storedBack: "水 · shuǐ\nI want water.",
                script: .pinyin
            )
            XCTAssertFalse(TextClassifier.containsHanzi(face.prompt), "\(kind) prompt: \(face.prompt)")
            XCTAssertFalse(TextClassifier.containsHanzi(face.answerPinyin), "\(kind) pinyin: \(face.answerPinyin)")
            XCTAssertFalse(TextClassifier.containsHanzi(face.answerGloss), "\(kind) gloss: \(face.answerGloss)")

            let row = ReviewText.deckRow(
                kind: kind,
                lemma: lemma,
                lemmaID: lemma.id,
                line: line,
                storedFront: "我要水。",
                storedBack: "水 · shuǐ\nI want water.",
                script: .pinyin
            )
            XCTAssertFalse(TextClassifier.containsHanzi(row.front), "\(kind) row front: \(row.front)")
            XCTAssertFalse(TextClassifier.containsHanzi(row.back), "\(kind) row back: \(row.back)")
        }
    }

    func testReviewTextClozeUsesPinyinPrompt() {
        let lemma = Lemma(id: 1, hanzi: "水", pinyin: "shuǐ", defs: ["water"])
        let face = ReviewText.face(
            kind: .cloze,
            lemma: lemma,
            lemmaID: 1,
            line: reviewLine(),
            storedFront: "我要___。",
            storedBack: "水 · shuǐ\nI want water.",
            script: .pinyin
        )
        XCTAssertEqual(face.prompt, "wǒ yào ___。")
        XCTAssertEqual(face.answerPinyin, "shuǐ")
        XCTAssertEqual(face.answerGloss, "water")
    }

    func testReviewTextClozeFallsBackToBlankForAStaleLine() {
        let lemma = Lemma(id: 9, hanzi: "茶", pinyin: "chá", defs: ["tea"])
        let face = ReviewText.face(
            kind: .cloze,
            lemma: lemma,
            lemmaID: 9,
            line: reviewLine(),
            storedFront: "我要___。",
            storedBack: "茶 · chá\ntea",
            script: .pinyin
        )
        XCTAssertEqual(face.prompt, "___")
        XCTAssertEqual(face.answerPinyin, "chá")
    }

    func testReviewTextMissingPinyinAndHanziGlossStayBlank() {
        let lemma = Lemma(id: 1, hanzi: "水", defs: ["water (水)"])
        let face = ReviewText.face(
            kind: .recognize,
            lemma: lemma,
            lemmaID: 1,
            line: reviewLine(),
            storedFront: "水",
            storedBack: "水 · water",
            script: .pinyin
        )
        XCTAssertEqual(face.prompt, "")
        XCTAssertEqual(face.answerGloss, "")
    }

    func testReviewTextFullModeKeepsStoredText() {
        let lemma = Lemma(id: 1, hanzi: "水", pinyin: "shuǐ", defs: ["water"])
        let face = ReviewText.face(
            kind: .recognize,
            lemma: lemma,
            lemmaID: 1,
            line: reviewLine(),
            storedFront: "水",
            storedBack: "水 · shuǐ\nwater",
            script: .hanzi
        )
        XCTAssertEqual(face.prompt, "水")
        XCTAssertEqual(face.answerGloss, "水 · shuǐ\nwater")

        let row = ReviewText.deckRow(
            kind: .recognize,
            lemma: lemma,
            lemmaID: 1,
            line: reviewLine(),
            storedFront: "水",
            storedBack: "水 · shuǐ\nwater",
            script: .hanzi
        )
        XCTAssertEqual(row.front, "水")
        XCTAssertEqual(row.back, "水 · shuǐ\nwater")
    }

    private func reviewLine() -> ClipLine {
        ClipLine(
            id: "line-review",
            idx: 0,
            startMs: 0,
            endMs: 1500,
            hanzi: "我要水。",
            pinyin: "wǒ yào shuǐ.",
            en: "I want water.",
            tokens: [
                Token(surface: "我", pinyin: "wǒ", lemmaID: 2),
                Token(surface: "要", pinyin: "yào", lemmaID: 3),
                Token(surface: "水", pinyin: "shuǐ", lemmaID: 1),
                Token(surface: "。", lemmaID: nil),
            ]
        )
    }

    @MainActor
    func testPreferencesStoreRoundTrip() throws {
        let suite = "MandarinLoopTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
        }
        var preferences = UserPreferences()
        preferences.goal = .travel
        preferences.dailyMinutes = 20
        let store = PreferencesStore(defaults: defaults)
        store.value = preferences

        let second = PreferencesStore(defaults: defaults)
        XCTAssertEqual(second.value.goal, .travel)
        XCTAssertEqual(second.value.dailyMinutes, 20)
    }

    @MainActor
    func testOldPreferencesWithoutLearningModeKeepTheirValues() throws {
        let suite = "MandarinLoopTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
        }

        let old: [String: Any] = [
            "goal": "travel",
            "level": 3,
            "charset": "traditional",
            "showHanzi": false,
            "showPinyin": false,
            "showEnglish": false,
            "toneColors": false,
            "dailyMinutes": 20,
            "playbackSpeed": 0.75,
            "reminderEnabled": true,
            "reminderHour": 8,
            "newCardsPerDay": 5,
            "newCardsDay": "2026-12-01",
            "newCardsSeen": 4,
            "hasCompletedOnboarding": true,
            "onboardingStepRaw": "display",
        ]
        let data = try JSONSerialization.data(withJSONObject: old)
        defaults.set(data, forKey: "mandarinloop.preferences.v1")

        var expected = UserPreferences()
        expected.goal = .travel
        expected.level = 3
        expected.charset = .traditional
        expected.showHanzi = false
        expected.showPinyin = false
        expected.showEnglish = false
        expected.toneColors = false
        expected.dailyMinutes = 20
        expected.playbackSpeed = 0.75
        expected.reminderEnabled = true
        expected.reminderHour = 8
        expected.newCardsPerDay = 5
        expected.newCardsDay = "2026-12-01"
        expected.newCardsSeen = 4
        expected.hasCompletedOnboarding = true
        expected.onboardingStepRaw = "display"
        expected.learningMode = .full

        let store = PreferencesStore(defaults: defaults)
        XCTAssertEqual(store.value, expected)

        var unknownMode = old
        unknownMode["learningMode"] = "futureMode"
        let unknownData = try JSONSerialization.data(withJSONObject: unknownMode)
        defaults.set(unknownData, forKey: "mandarinloop.preferences.v1")
        XCTAssertEqual(PreferencesStore(defaults: defaults).value, expected)

        var wrongTypeMode = old
        wrongTypeMode["learningMode"] = 42
        let wrongTypeData = try JSONSerialization.data(withJSONObject: wrongTypeMode)
        defaults.set(wrongTypeData, forKey: "mandarinloop.preferences.v1")
        XCTAssertEqual(PreferencesStore(defaults: defaults).value, expected)

        var updated = expected
        updated.learningMode = .listenAndSpeak
        let listeningStore = PreferencesStore(defaults: defaults)
        listeningStore.value = updated

        XCTAssertEqual(PreferencesStore(defaults: defaults).value, updated)
    }

    @MainActor
    func testSeedContentLoadsAndSearchFindsNihao() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("MandarinLoopTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = ContentStore(bundle: .main, importDatabase: true, storageDirectory: directory)
        XCTAssertGreaterThan(store.lemmas.count, 250)
        XCTAssertGreaterThan(store.clips.count, 10)
        XCTAssertGreaterThan(store.lessons.count, 0)
        XCTAssertGreaterThan(store.rolePlays.count, 0)
        let results = store.search("nihao")
        XCTAssertTrue(results.contains { $0.hanzi == "你好" })
        XCTAssertTrue(store.search("").isEmpty)
        XCTAssertGreaterThan(store.search("谢谢").count, 0)
    }

    @MainActor
    func testInMemoryUserStoreStartsWithNoData() throws {
        let container = try AppEnvironment.makeContainer(inMemory: true)
        let store = UserDataStore(container: container)
        XCTAssertTrue(store.knownLemmaIDs().isEmpty)
        XCTAssertTrue(store.dueCards().isEmpty)
        XCTAssertEqual(store.currentStreak(), 0)
        XCTAssertFalse(store.profile().onboardingDone)
    }
}
