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
        tap(q(app, "Freies Training starten"))
        sleep(8)
        if q(app, "Freies Training starten").exists { q(app, "Freies Training starten").tap() }
        tap(app.buttons["Übung hinzufügen"].firstMatch)
        shot("1-hinzufuegen")
        tap(q(app, "Gerät"))
        sleep(1)
        tap(app.buttons["Maschine"].firstMatch)
        sleep(1)
        shot("2-menue")
        tap(app.buttons["Kabelzug"].firstMatch)
        sleep(1)
        shot("3-menue-zwei")
        tap(app.buttons["Fertig"].firstMatch)
        shot("4-kabel-maschine")
        app.swipeUp()
        shot("5-gescrollt")
        app.swipeDown()
        tap(app.buttons["Filter zurücksetzen"].firstMatch)
        tap(q(app, "Bankdrücken"))
        sleep(2)
        tap(app.buttons["Übungsaktionen"].firstMatch)
        sleep(1)
        tap(q(app, "Tauschen"))
        sleep(1)
        shot("7-ersetzen")
        tap(app.searchFields.firstMatch)
        app.typeText("curl")
        shot("8-keine-treffer")
        tap(app.buttons["Alle Übungen"].firstMatch)
        shot("9-alle")
        app.buttons["Abbrechen"].firstMatch.tap()
        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        app.launch()
        sleep(3)
        tap(app.buttons["Übungsaktionen"].firstMatch)
        tap(q(app, "Tauschen"))
        shot("a-grosse-schrift")
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_AT"]
        app.launch()
        sleep(3)
        app.buttons.element(boundBy: 0).tap()
        sleep(2)
        tap(app.tabBars.buttons["Übungen"].firstMatch)
        shot("b-bibliothek")
        app.swipeUp()
        shot("c-bibliothek-gescrollt")
    }
}
