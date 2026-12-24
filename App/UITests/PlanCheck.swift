import XCTest

final class PlanCheck: XCTestCase {
    @MainActor private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 2)
        let a = XCTAttachment(image: XCUIScreen.main.screenshot().image, quality: .medium)
        a.name = name; a.lifetime = .keepAlways; add(a)
    }

    @MainActor private func run(_ prefix: String, _ extra: [String]) {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-planCheck", "-AppleLanguages", "(de)", "-AppleLocale", "de_AT"] + extra
        app.launch()
        shot(prefix + "1-summary")
        let open = app.buttons["Plan aktualisieren"]
        for _ in 0..<4 where !open.isHittable { app.swipeUp() }
        open.tap()
        shot(prefix + "2-review")
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'entfernt'")).firstMatch
        for _ in 0..<4 where !row.isHittable { app.swipeUp() }
        row.tap()
        shot(prefix + "3-declined")
        app.buttons["5 Änderungen übernehmen"].tap()
        shot(prefix + "4-done")
        XCTAssertTrue(app.staticTexts["Plan aktualisiert"].exists)
    }

    @MainActor func testNormal() { run("n", []) }
    @MainActor func testLarge() { run("x", ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]) }
}
