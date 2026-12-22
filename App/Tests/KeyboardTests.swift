import Testing
import UIKit

@testable import JustAnotherGymApp

@Suite("Keyboard dismissal")
@MainActor
struct KeyboardTests {
    @Test("Taps in text inputs keep the keyboard, taps elsewhere close it")
    func outsideTaps() {
        let container = UIView()
        let field = UITextField()
        let editor = UITextView()
        let fieldContent = UIView()
        let button = UIButton()
        container.addSubview(field)
        container.addSubview(editor)
        container.addSubview(button)
        field.addSubview(fieldContent)

        #expect(!Keyboard.shouldDismiss(touching: field))
        #expect(!Keyboard.shouldDismiss(touching: fieldContent))
        #expect(!Keyboard.shouldDismiss(touching: editor))
        #expect(Keyboard.shouldDismiss(touching: button))
        #expect(Keyboard.shouldDismiss(touching: container))
        #expect(Keyboard.shouldDismiss(touching: nil))
    }
}
