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
        let goals = (1...8).map { index in
            ["id": String(index), "title": "Goal \(index)", "period": "lifetime",
             "key": "", "status": "active"]
        }
        let data = try JSONSerialization.data(withJSONObject: [
            "day": "", "habits": habits, "goals": goals, "categories": []
        ])
        app.launchEnvironment["EVOLVE_WATCH_TEST_SNAPSHOT"] = String(decoding: data, as: UTF8.self)
        app.launchEnvironment["EVOLVE_WATCH_TAB"] = String(page)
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
