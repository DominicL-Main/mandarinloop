import XCTest
import SwiftData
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
    func testInMemoryUserStoreStartsWithNoData() throws {
        let container = try AppEnvironment.makeContainer(inMemory: true)
        let store = UserDataStore(container: container)
        XCTAssertTrue(store.knownLemmaIDs().isEmpty)
        XCTAssertTrue(store.dueCards().isEmpty)
        XCTAssertEqual(store.currentStreak(), 0)
        XCTAssertFalse(store.profile().onboardingDone)
    }
}
