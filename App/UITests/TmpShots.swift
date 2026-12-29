import XCTest

@MainActor
final class TmpShots: XCTestCase {
    func shot(_ n: String) {
        sleep(1)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/shots/\(n).png"))
    }
    func q(_ app: XCUIApplication, _ p: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", p)).firstMatch
    }
    func tap(_ e: XCUIElement) {
        if e.waitForExistence(timeout: 20) { e.tap() } else { print("MISSING \(e)"); shot("missing") }
    }
    func testShots() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_AT"]
        app.launch()
        tap(app.tabBars.buttons["Übungen"].firstMatch)
        sleep(6)
        if app.tabBars.buttons["Übungen"].firstMatch.exists { app.tabBars.buttons["Übungen"].firstMatch.tap() }
        shot("b-bibliothek")
        app.swipeUp()
        shot("c-bibliothek-gescrollt")
        app.swipeDown()
        tap(q(app, "Muskel"))
        shot("d-muskelmenue")
        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        app.launch()
        tap(q(app, "Freies Training starten"))
        sleep(4)
        if q(app, "Freies Training starten").exists { q(app, "Freies Training starten").tap() }
        tap(app.buttons["Übung hinzufügen"].firstMatch)
        shot("e-gross")
        tap(q(app, "Bankdrücken"))
        tap(app.buttons["Übungsaktionen"].firstMatch)
        tap(q(app, "Tauschen"))
        shot("f-gross-ersetzen")
    }
}
