import UIKit

/// Ends text input anywhere in the app.
@MainActor
enum Keyboard {
    /// Resigns the focused field, which also commits its pending value.
    static func dismiss() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}
