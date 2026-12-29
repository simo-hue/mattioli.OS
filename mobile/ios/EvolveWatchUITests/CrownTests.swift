#if targetEnvironment(simulator)
import XCTest

@MainActor final class CrownTests: XCTestCase {
    private let app = XCUIApplication()

    private func launch(page: Int = 0) throws {
        let habits = (1...8).map { index -> [String: Any] in
            ["id": String(index), "title": "Habit \(index)", "color": 0x52c9ff,
             "weekdays": [], "status": "", "amount": 0, "limit": false,
             "automatic": false, "manual": false, "unknown": false]
        }
        let calendar = Calendar(identifier: .gregorian)
        let now = Date()
        let offset = (calendar.component(.weekday, from: now) + 5) % 7
        let monday = calendar.date(byAdding: .day, value: -offset, to: now)!
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let week = formatter.string(from: monday)
        let month = String(formatter.string(from: now).prefix(7))
        var goals = (1...8).map { index in
            ["id": String(index), "title": "Goal \(index)", "period": "weekly",
             "key": week, "status": "active"]
        }
        goals.append(["id": "9", "title": "Monthly goal", "period": "monthly",
                      "key": month, "status": "active"])
        let data = try JSONSerialization.data(withJSONObject: [
            "day": "", "habits": habits, "goals": goals, "categories": []
        ])
        app.launchEnvironment["EVOLVE_WATCH_TEST_SNAPSHOT"] = String(decoding: data, as: UTF8.self)
        app.launchEnvironment["EVOLVE_WATCH_TAB"] = String(page)
        app.launchArguments = ["-AppleLanguages", "(en)"]
        app.launch()
    }

    private func reopen() {
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5))
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))
    }

    private func assertCrownScrolls(_ row: XCUIElement, line: UInt = #line) {
        XCTAssertTrue(row.waitForExistence(timeout: 3), line: line)
        let before = row.frame.minY
        // No swipes or taps first. They would restore focus and hide the bug.
        XCUIDevice.shared.rotateDigitalCrown(delta: 0.45)
        XCTAssertLessThan(row.frame.minY, before - 15, line: line)
    }

    func testTodayAtLaunch() throws {
        try launch()
        assertCrownScrolls(app.buttons["Habit 1"])
    }

    func testTodayAfterReopening() throws {
        try launch()
        reopen()
        assertCrownScrolls(app.buttons["Habit 1"])
    }

    func testGoalsSwitchPeriods() throws {
        try launch(page: 1)
        XCTAssertTrue(app.staticTexts["Goal 1"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Monthly goal"].exists)
        let title = app.staticTexts["Goals"]
        let selector = app.buttons["goals.period"]
        let add = app.buttons["New goal"]
        XCTAssertLessThanOrEqual(title.frame.maxX, selector.frame.minX)
        XCTAssertLessThanOrEqual(selector.frame.maxX, add.frame.minX)
        XCTAssertEqual(title.frame.midY, selector.frame.midY, accuracy: 2)
        XCTAssertEqual(add.frame.midY, selector.frame.midY, accuracy: 2)
        XCTAssertEqual(selector.label, "This week")
        selector.tap()
        app.buttons["This month"].tap()
        XCTAssertTrue(app.staticTexts["Monthly goal"].waitForExistence(timeout: 3))
        XCTAssertEqual(selector.label, "This month")
        XCTAssertFalse(app.staticTexts["Goal 1"].exists)
    }

    func testGoalsAfterReopening() throws {
        try launch(page: 1)
        reopen()
        assertCrownScrolls(app.staticTexts["Goal 1"])
    }

    func testCheckInAfterReopening() throws {
        try launch(page: 2)
        reopen()
        let initialScore = app.staticTexts["5 / 10"]
        XCTAssertTrue(initialScore.waitForExistence(timeout: 3))
        XCUIDevice.shared.rotateDigitalCrown(delta: 0.45)
        XCTAssertFalse(initialScore.exists)
    }
}
#endif
