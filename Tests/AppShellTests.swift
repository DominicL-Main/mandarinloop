import XCTest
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
        XCTAssertEqual(preferences.phraseSources, [.watchAll, .lessons, .rolePlays])
        XCTAssertEqual(preferences.phrasePracticeMode, .mixed)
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
        preferences.phraseSources = [.watchSaved, .lessons]
        preferences.phrasePracticeMode = .speak
        let store = PreferencesStore(defaults: defaults)
        store.value = preferences

        let second = PreferencesStore(defaults: defaults)
        XCTAssertEqual(second.value.goal, .travel)
        XCTAssertEqual(second.value.dailyMinutes, 20)
        XCTAssertEqual(second.value.phraseSources, [.watchSaved, .lessons])
        XCTAssertEqual(second.value.phrasePracticeMode, .speak)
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
        XCTAssertEqual(store.phraseProgressSummary().introduced, 0)
        XCTAssertFalse(store.profile().onboardingDone)
    }

    @MainActor
    func testPhraseProgressUpdatesOneRecordPerPhrase() throws {
        let container = try AppEnvironment.makeContainer(inMemory: true)
        let store = UserDataStore(container: container)
        let phrase = StudyPhrase(
            id: "p_我要面条",
            hanzi: "我要面条。",
            pinyin: "wǒ yào miàntiáo",
            english: "I want noodles.",
            sourceTitle: "Watch · Ordering noodles"
        )
        var state = PhraseMasteryState(phraseID: phrase.id)
        state.apply(kind: .listenChoice, correct: true, now: Date())
        store.recordPhraseAnswer(phrase: phrase, state: state, spoken: false)

        XCTAssertEqual(store.phraseRecords().count, 1)
        XCTAssertEqual(store.phraseStates()[phrase.id]?.meaningMastery, 1)
        XCTAssertEqual(store.phraseProgressSummary().introduced, 1)
        XCTAssertEqual(store.phraseProgressSummary().listeningReady, 0)

        state.apply(kind: .produceSpeak, correct: true, now: Date())
        store.recordPhraseAnswer(phrase: phrase, state: state, spoken: true)

        XCTAssertEqual(store.phraseRecords().count, 1)
        XCTAssertEqual(store.phraseStates()[phrase.id]?.productionMastery, 1)
        XCTAssertEqual(store.phraseProgressSummary().introduced, 1)
        XCTAssertGreaterThanOrEqual(store.todaySpokenLines(), 1)
        XCTAssertEqual(store.overallRetention(), 1.0, accuracy: 0.001)
        XCTAssertGreaterThanOrEqual(store.phraseForecast().reduce(0) { $0 + $1.count }, 1)
    }
}
