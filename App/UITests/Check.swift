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
        for round in 0..<20 {
            Thread.sleep(forTimeInterval: 2)
            if result.exists, result.label.hasPrefix("finished") { break }
            // The permission sheet belongs to another process, so it is tapped by position.
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.514)).tap()
            Thread.sleep(forTimeInterval: 1)
            shot("h-\(round)")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)).tap()
        }
        print("CHECK result \(result.label)")
        shot("h9-result")
    }

    @MainActor func testEnergy() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiCheck", "-energyCheck", "-noWeights", "-AppleLanguages", "(de)", "-AppleLocale", "de_AT"]
        app.launch()
        shot("k1-none")
        app.launchArguments.append("-oldWeight")
        app.launch()
        shot("k2-old")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Geschätzt mit'")).firstMatch.tap()
        shot("k3-editor")
        app.buttons["Speichern"].firstMatch.tap()
        shot("k4-new")
    }
    @MainActor func testHealthSettings() {
        let app = start([])
        app.tabBars.buttons["Einstellungen"].tap()
        shot("s1-settings")
        app.buttons["Apple Health"].firstMatch.tap()
        shot("s2-health")
    }
    @MainActor func testCalendar() {
        let app = start([])
        app.tabBars.buttons["Training"].firstMatch.tap()
        let strip = app.buttons.matching(NSPredicate(format: "label CONTAINS '7 Tage' OR label CONTAINS[c] 'Trainingskalender'")).firstMatch
        if strip.waitForExistence(timeout: 5) { strip.tap() } else { print("CHECK tree \(app.debugDescription.prefix(6000))") }
        shot("c1-calendar")
        let day = app.buttons.matching(NSPredicate(format: "label CONTAINS '14. Dezember 2026'")).firstMatch
        day.tap()
        shot("c2-day")
        app.buttons["Gewicht eintragen"].firstMatch.tap()
        shot("c3-add")
        app.buttons["Speichern"].firstMatch.tap()
        shot("c4-added")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Körpergewicht'")).firstMatch.press(forDuration: 1.5)
        shot("c5-menu")
        app.buttons["Eintrag löschen"].firstMatch.tap()
        shot("c6-ask")
        app.alerts.buttons["Löschen"].tap()
        shot("c7-deleted")
    }
    @MainActor func testSwitch() {
        let app = start([])
        app.tabBars.buttons["Einstellungen"].tap()
        let toggle = app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Körpergewicht erfassen'")).firstMatch
        func flip() { toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap() }
        flip()
        shot("t1-ask")
        app.alerts.buttons["Abbrechen"].tap()
        shot("t2-cancelled")
        flip()
        app.alerts.buttons["Einträge behalten"].tap()
        shot("t3-off")
        app.tabBars.buttons["Statistik"].tap()
        shot("t4-stats")
        app.tabBars.buttons["Einstellungen"].tap()
        flip()
        app.tabBars.buttons["Statistik"].tap()
        shot("t5-back")
    }
    @MainActor func testEmpty() {
        let app = start(["-noWeights"])
        shot("e1-card")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Gewicht eintragen'")).firstMatch.tap()
        app.buttons["Speichern"].firstMatch.tap()
        shot("e2-error")
    }

    @MainActor func testAsk() {
        let app = start(["-stubHealth"])
        app.tabBars.buttons["Einstellungen"].tap()
        app.buttons["Apple Health"].firstMatch.tap()
        func flip(_ label: String) {
            app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
                .coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        }
        flip("Geschätzte Kalorien")
        shot("a1-calories")
        app.alerts.buttons["Abbrechen"].tap()
        shot("a2-cancelled")
        flip("Trainings schreiben")
        shot("a3-workouts")
        app.alerts.buttons["Aus Apple Health löschen"].tap()
        flip("In Apple Health speichern")
        shot("a4-weight")
        app.alerts.buttons["In Apple Health behalten"].tap()
        shot("a5-off")
        app.navigationBars.buttons.firstMatch.tap()
        flip("Körpergewicht erfassen")
        shot("a6-body-weight")
        app.alerts.buttons["Einträge löschen"].tap()
        flip("Körpergewicht erfassen")
        flip("Körpergewicht erfassen")
        shot("a7-only-health")
        app.alerts.buttons["Aus Apple Health löschen"].tap()
        flip("Körpergewicht erfassen")
        flip("Körpergewicht erfassen")
        shot("a8-nothing-left")
    }
}
