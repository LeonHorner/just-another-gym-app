import XCTest

final class Check: XCTestCase {
    @MainActor private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 1)
        let a = XCTAttachment(image: XCUIScreen.main.screenshot().image, quality: .medium)
        a.name = name; a.lifetime = .keepAlways; add(a)
    }

    @MainActor private func start(_ extra: [String]) -> XCUIApplication {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-uiCheck", "-AppleLanguages", "(de)", "-AppleLocale", "de_AT"] + extra
        app.launch()
        app.tabBars.buttons["Statistik"].tap()
        return app
    }

    @MainActor private func run(_ p: String, _ extra: [String]) {
        let app = start(extra)
        shot(p + "1-card")
        app.buttons.matching(NSPredicate(format: "label CONTAINS '12 Wochen' AND label CONTAINS 'kg'")).firstMatch.tap()
        shot(p + "2-history")
        app.navigationBars.buttons["Gewicht eintragen"].tap()
        shot(p + "3-editor")
        app.buttons["Erhöhen"].firstMatch.tap()
        app.textFields.firstMatch.tap()
        shot(p + "4-typing")
        app.buttons["Speichern"].firstMatch.tap()
        shot(p + "5-saved")
        app.swipeUp()
        app.buttons.matching(NSPredicate(format: "label CONTAINS '78,1'")).firstMatch.tap()
        shot(p + "6-edit")
    }

    @MainActor func testNormal() { run("n", []) }
    @MainActor func testLarge() { run("x", ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]) }
    @MainActor func testEmpty() {
        let app = start(["-noWeights"])
        shot("e1-card")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Gewicht eintragen'")).firstMatch.tap()
        app.buttons["Speichern"].firstMatch.tap()
        shot("e2-error")
    }
}
