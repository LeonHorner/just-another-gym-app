import XCTest

final class CalendarCheck: XCTestCase {
    @MainActor private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 1)
        let a = XCTAttachment(image: XCUIScreen.main.screenshot().image, quality: .medium)
        a.name = name; a.lifetime = .keepAlways; add(a)
    }

    @MainActor func testBack() {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-calendarCheck"]
        app.launch()
        func swipeBack(_ from: CGFloat, _ hold: TimeInterval, _ velocity: XCUIGestureVelocity) {
            app.coordinate(withNormalizedOffset: CGVector(dx: from, dy: 0.6)).press(
                forDuration: hold, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.6)),
                withVelocity: velocity, thenHoldForDuration: 0)
            Thread.sleep(forTimeInterval: 1.5)
        }
        let gestures: [(CGFloat, TimeInterval, XCUIGestureVelocity)] = [
            (0, 0.1, .default), (0.005, 0.02, .fast), (0.01, 0.05, .fast), (0.4, 0.02, .fast), (0.2, 0.02, .slow),
        ]
        // Baseline: a view that was already pushed before this change.
        for (n, g) in gestures.enumerated() {
            app.swipeUp()
            let all = app.buttons["See all"]
            if all.exists { all.tap() }
            Thread.sleep(forTimeInterval: 1)
            let opened = app.navigationBars["Workout history"].exists
            swipeBack(g.0, g.1, g.2)
            print("CHECK baseline \(n) opened \(opened) back \(!app.navigationBars["Workout history"].exists)")
        }
        if app.navigationBars["Workout history"].exists { app.navigationBars.buttons.element(boundBy: 0).tap() }
        app.swipeDown(); app.swipeDown()
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'workout' AND label CONTAINS '7'")).firstMatch.tap()
        func day(_ n: Int) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "label CONTAINS 'December \(n), 2026'")).firstMatch
        }
        day(16).tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'FitInn'")).firstMatch
        let calendar = app.navigationBars["Training calendar"]
        for (n, g) in gestures.enumerated() {
            if calendar.exists { row.tap() }
            Thread.sleep(forTimeInterval: 1)
            let opened = !calendar.exists
            swipeBack(g.0, g.1, g.2)
            print("CHECK workout \(n) opened \(opened) back \(calendar.exists)")
        }
        if calendar.exists { row.tap() }
        app.buttons["Edit"].tap(); shot("n1-edit")
        swipeBack(0, 0.1, .default); swipeBack(0.4, 0.02, .fast)
        print("CHECK editing kept \(!calendar.exists)")
        app.buttons["Cancel"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["Today"].tap(); shot("n2-today"); print("CHECK today \(day(21).frame)")
        day(31).tap(); shot("n3-31"); print("CHECK 31 \(day(31).frame)")
        day(31).tap(); app.swipeUp(); app.swipeUp(); shot("n4-end")
    }
}
