import XCTest

/// Uses the real card, because a unit test can neither trigger a gesture nor read the accessibility traits.
@MainActor
final class ExerciseCardUITests: XCTestCase {
    func testTapOnTheCardBesideItsButtonsOpensTheDetails() {
        continueAfterFailure = false
        let app = openWorkoutWithBenchPress()
        let actions = app.buttons["Exercise actions"].firstMatch
        XCTAssertTrue(actions.waitForExistence(timeout: 10))

        // The padding of the card, beside the button.
        actions.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5))
            .withOffset(CGVector(dx: 8, dy: 0))
            .tap()

        XCTAssertTrue(app.navigationBars["Bench Press"].waitForExistence(timeout: 10))
    }

    func testOnlyALoggedSetIsMarkedAsSelected() {
        continueAfterFailure = false
        let app = openWorkoutWithBenchPress()

        let checkOff = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Set 1, Log set'")
        ).firstMatch
        XCTAssertTrue(checkOff.waitForExistence(timeout: 10))

        XCTAssertFalse(checkOff.isSelected)
    }

    /// The workout of an earlier test is still running and opens by itself.
    private func openWorkoutWithBenchPress() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let actions = app.buttons["Exercise actions"].firstMatch
        let either = app.buttons.matching(
            NSPredicate(
                format: "label == 'Exercise actions' OR label BEGINSWITH 'Start free workout'"
            )
        )
        XCTAssertTrue(either.firstMatch.waitForExistence(timeout: 20))
        if !actions.exists {
            tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start free workout'")))
            tap(app.buttons.matching(identifier: "Add exercise"))
            tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Bench Press'")))
        }
        return app
    }

    private func tap(_ query: XCUIElementQuery, line: UInt = #line) {
        let element = query.firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 20), "\(query) is missing", line: line)
        element.tap()
    }
}
