import XCTest

/// Taps the real card, because a gesture cannot be triggered from a unit test.
@MainActor
final class ExerciseCardUITests: XCTestCase {
    func testTapOnTheCardBesideItsButtonsOpensTheDetails() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start free workout'")))
        tap(app.buttons.matching(identifier: "Add exercise"))
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Bench Press'")))
        let actions = app.buttons["Exercise actions"].firstMatch
        XCTAssertTrue(actions.waitForExistence(timeout: 10))

        // The padding of the card, beside the button.
        actions.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5))
            .withOffset(CGVector(dx: 8, dy: 0))
            .tap()

        XCTAssertTrue(app.navigationBars["Bench Press"].waitForExistence(timeout: 10))
    }

    private func tap(_ query: XCUIElementQuery, line: UInt = #line) {
        let element = query.firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 20), "\(query) is missing", line: line)
        element.tap()
    }
}
