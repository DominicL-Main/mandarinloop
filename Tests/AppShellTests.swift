import XCTest
@testable import MandarinLoop

final class AppShellTests: XCTestCase {

    @MainActor
    func testEnvironmentDefaults() {
        let environment = AppEnvironment(contentBaseURL: nil)
        XCTAssertNil(environment.contentBaseURL)
        XCTAssertEqual(environment.preferences.level, 1)
        XCTAssertEqual(environment.preferences.dailyMinutes, 10)
        XCTAssertEqual(environment.preferences.charset, .simplified)
        XCTAssertTrue(environment.preferences.toneColors)
    }

    @MainActor
    func testEnvironmentKeepsInjectedPreferences() {
        var preferences = UserPreferences()
        preferences.goal = .travel
        preferences.level = 2
        preferences.charset = .traditional

        let environment = AppEnvironment(preferences: preferences, contentBaseURL: URL(string: "https://example.com"))
        XCTAssertEqual(environment.preferences.goal, .travel)
        XCTAssertEqual(environment.preferences.level, 2)
        XCTAssertEqual(environment.preferences.charset, .traditional)
        XCTAssertNotNil(environment.contentBaseURL)
    }

    func testAllGoalsHaveTitles() {
        for goal in LearningGoal.allCases {
            XCTAssertFalse(goal.title.isEmpty)
        }
        XCTAssertFalse(ChineseCharset.traditional.title.isEmpty)
    }
}
