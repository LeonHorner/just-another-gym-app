import Foundation
import Testing

@Suite("Accent color")
struct AccentColorTests {
    @Test("the app uses the accent color of its asset catalog instead of the system blue")
    func appDeclaresItsAccentColor() {
        #expect(
            Bundle.main.object(forInfoDictionaryKey: "NSAccentColorName") as? String
                == "AccentColor"
        )
    }
}
