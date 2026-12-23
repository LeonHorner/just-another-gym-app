import XCTest

final class CalendarCheck: XCTestCase {
    @MainActor private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 1)
        let a = XCTAttachment(image: XCUIScreen.main.screenshot().image, quality: .medium)
        a.name = name; a.lifetime = .keepAlways; add(a)
    }

    @MainActor private func run(_ prefix: String, _ extra: [String]) {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-calendarCheck"] + extra
        app.launch()
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'workout' AND label CONTAINS '7'")).firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Training calendar"].waitForExistence(timeout: 5))
        shot(prefix + "1-open")
        func day(_ n: Int) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "label CONTAINS 'December \(n), 2026'")).firstMatch
        }
        func log(_ s: String) { print("CHECK \(prefix) \(s)") }
        log("today \(day(21).frame) hittable \(day(21).isHittable) screen \(app.frame)")
        guard day(18).exists else { return XCTFail("no day") }
        day(18).tap(); shot(prefix + "2-none"); log("18 \(day(18).frame)")
        day(19).tap(); shot(prefix + "3-one"); log("19 \(day(19).frame)")
        day(17).tap(); shot(prefix + "4-two"); log("17 \(day(17).frame)")
        day(16).tap(); shot(prefix + "5-four"); log("16 \(day(16).frame)")
        app.swipeDown(velocity: .slow)
        Thread.sleep(forTimeInterval: 1)
        shot(prefix + "6-scrolled")
        let before = day(16).frame
        log("before \(before)")
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'min'")).firstMatch
        row.tap(); shot(prefix + "7-workout")
        XCTAssertFalse(app.navigationBars["Training calendar"].exists)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        shot(prefix + "8-back")
        XCTAssertEqual(day(16).frame, before)
        XCTAssertTrue(day(16).isSelected)
        row.tap(); Thread.sleep(forTimeInterval: 1)
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.0, dy: 0.5))
        edge.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(app.navigationBars["Training calendar"].exists)
        XCTAssertEqual(day(16).frame, before)
        row.tap(); app.buttons["Edit"].tap(); shot(prefix + "9-edit")
        app.buttons["Cancel"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["Today"].tap(); shot(prefix + "a-today"); log("today \(day(21).frame)")
        day(31).tap(); shot(prefix + "b-31"); log("31 \(day(31).frame) hittable \(day(31).isHittable)")
        day(31).tap(); app.swipeUp(); app.swipeUp(); shot(prefix + "c-end")
    }

    @MainActor func testNormal() { run("n", []) }
    @MainActor func testLarge() { run("x", ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]) }
}
