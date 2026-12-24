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
    @MainActor func testHealth() {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-uiCheck", "-healthCheck", "-noWeights", "-AppleLanguages", "(de)", "-AppleLocale", "de_AT"]
        app.launch()
        let result = app.staticTexts["checkResult"]
        for round in 0..<30 {
            Thread.sleep(forTimeInterval: 2)
            if result.exists, result.label.hasPrefix("finished") { break }
            for host in [app, XCUIApplication(bundleIdentifier: "com.apple.HealthPrivacyService")] {
                let all = host.tables.cells.matching(NSPredicate(format: "label CONTAINS[c] 'aktivieren' OR label CONTAINS[c] 'turn on all'")).firstMatch
                if all.exists { shot("h-permission\(round)"); all.tap(); Thread.sleep(forTimeInterval: 1) }
                for name in ["Erlauben", "Allow"] where host.buttons[name].exists && host.buttons[name].isEnabled {
                    host.buttons[name].tap()
                }
            }
            if round == 8 { print("CHECK tree \(app.debugDescription.prefix(6000))") }
        }
        print("CHECK result \(result.label)")
        shot("h9-result")
    }

    @MainActor func testHealthSettings() {
        let app = start([])
        app.tabBars.buttons["Einstellungen"].tap()
        shot("s1-settings")
        app.buttons["Apple Health"].firstMatch.tap()
        shot("s2-health")
    }
    @MainActor func testEmpty() {
        let app = start(["-noWeights"])
        shot("e1-card")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Gewicht eintragen'")).firstMatch.tap()
        app.buttons["Speichern"].firstMatch.tap()
        shot("e2-error")
    }
}
