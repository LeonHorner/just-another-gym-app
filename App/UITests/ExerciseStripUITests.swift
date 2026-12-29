import XCTest

/// Uses the real strip, because a unit test can neither hold a pill nor scroll the strip below it.
@MainActor
final class ExerciseStripUITests: XCTestCase {
    /// The finger rests at the edge, so only a strip that scrolls by itself reaches the other end.
    func testHoldingAPillAtAnEdgeScrollsTheStripToItsEnd() {
        continueAfterFailure = false
        let app = openEmptyWorkout()
        let names = [
            "Back Extension", "Bench Dip", "Bench Press", "Bent-Over Row", "Biceps Curl",
            "Bulgarian Split Squat",
        ]
        for name in names {
            tap(app.buttons.matching(NSPredicate(format: "label == 'Exercise'")))
            tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)))
        }
        XCTAssertTrue(app.buttons[names[5]].waitForExistence(timeout: 10))
        let window = app.windows.firstMatch
        scrollToStart(of: app.buttons[names[0]], in: window)
        app.buttons[names[0]].tap()
        XCTAssertEqual(order(of: names, in: app), names)
        XCTAssertGreaterThan(app.buttons[names[5]].frame.minX, window.frame.maxX)

        hold(app.buttons[names[0]], atX: 0.97, of: window)

        XCTAssertEqual(order(of: names, in: app), Array(names.dropFirst()) + [names[0]])
        XCTAssertLessThan(app.buttons[names[0]].frame.maxX, window.frame.maxX)
        XCTAssertTrue(app.buttons[names[0]].isSelected)

        hold(app.buttons[names[0]], atX: 0.03, of: window)

        XCTAssertEqual(order(of: names, in: app), names)
        XCTAssertGreaterThanOrEqual(app.buttons[names[0]].frame.minX, window.frame.minX)
        // Other tests continue a running workout.
        discardWorkout(in: app)
    }

    private func openEmptyWorkout() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let overview = app.buttons["Workout overview"].firstMatch
        let start = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Start free workout'")
        )
        let either = app.buttons.matching(
            NSPredicate(
                format: "label == 'Workout overview' OR label BEGINSWITH 'Start free workout'"
            )
        )
        XCTAssertTrue(either.firstMatch.waitForExistence(timeout: 20))
        if overview.exists {
            discardWorkout(in: app)
        }
        tapAfterLaunch(start, opens: app.buttons.matching(identifier: "Workout overview"))
        return app
    }

    private func discardWorkout(in app: XCUIApplication) {
        // A workout of an earlier test is discarded right after the launch.
        let finish = app.buttons.matching(identifier: "Finish workout")
        tapAfterLaunch(app.buttons.matching(identifier: "Workout overview"), opens: finish)
        tap(finish)
        tap(app.buttons.matching(identifier: "Discard workout"))
        XCTAssertTrue(
            app.buttons["Workout overview"].firstMatch.waitForNonExistence(timeout: 10)
        )
    }

    /// The strip shows the exercise added last. XCTest does not scroll it to a pill by itself.
    private func scrollToStart(of pill: XCUIElement, in window: XCUIElement) {
        let origin = window.coordinate(withNormalizedOffset: .zero)
        let y = pill.frame.midY
        for _ in 0..<6 where pill.frame.minX < window.frame.minX {
            origin.withOffset(CGVector(dx: window.frame.width * 0.2, dy: y))
                .press(
                    forDuration: 0.05,
                    thenDragTo: origin.withOffset(CGVector(dx: window.frame.width * 0.9, dy: y))
                )
        }
        XCTAssertTrue(pill.isHittable)
    }

    private func hold(_ pill: XCUIElement, atX x: CGFloat, of window: XCUIElement) {
        let start = pill.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let edge = window.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: window.frame.width * x, dy: pill.frame.midY))
        start.press(
            forDuration: 0.8,
            thenDragTo: edge,
            withVelocity: .default,
            thenHoldForDuration: 5
        )
    }

    private func order(of names: [String], in app: XCUIApplication) -> [String] {
        names.map { (name: $0, x: app.buttons[$0].frame.minX) }
            .sorted { $0.x < $1.x }
            .map(\.name)
    }
}
