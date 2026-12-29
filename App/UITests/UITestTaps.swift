import XCTest

@MainActor
extension XCTestCase {
    /// The first launch on a fresh simulator is busy for many seconds and can lose a tap. Such a tap is repeated
    /// once, and only while the button is still there because nothing opened.
    func tapAfterLaunch(
        _ query: XCUIElementQuery,
        opens next: XCUIElementQuery,
        line: UInt = #line
    ) {
        tap(query, line: line)
        if !next.firstMatch.waitForExistence(timeout: 10), query.firstMatch.exists {
            query.firstMatch.tap()
        }
    }

    func tap(_ query: XCUIElementQuery, line: UInt = #line) {
        let element = query.firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 20), "\(query) is missing", line: line)
        element.tap()
    }
}
