import XCTest

@MainActor
final class LockTests: XCTestCase {
    func testLock() throws {
        var i = 0
        for appearance in [XCUIDevice.Appearance.light, .dark] {
            for kind in ["old", "new"] {
                XCUIDevice.shared.appearance = appearance
                let app = XCUIApplication()
                app.launchEnvironment["TMP_LA"] = kind
                app.launch()
                sleep(6)
                let lock = NSSelectorFromString("pressLockButton")
                XCUIDevice.shared.perform(lock)
                sleep(2)
                XCUIDevice.shared.perform(lock)
                sleep(5)
                let image = XCUIScreen.main.screenshot().image
                let f = UIGraphicsImageRendererFormat()
                f.scale = 1.5
                let data = UIGraphicsImageRenderer(size: image.size, format: f).image { _ in
                    image.draw(in: CGRect(origin: .zero, size: image.size))
                }.jpegData(compressionQuality: 0.8)
                try data?.write(to: URL(fileURLWithPath: "/tmp/la\(i).jpg"))
                i += 1
                XCUIDevice.shared.press(.home)
                sleep(1)
            }
        }
    }
}
