import SwiftUI
import UIKit

/// Ends text input anywhere in the app.
@MainActor
enum Keyboard {
    /// Resigns the focused field, which also commits its pending value.
    static func dismiss() {
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil,
            from: nil,
            for: nil
        )
    }

    /// Taps inside a text input keep the keyboard; everything else above the keyboard closes it.
    static func shouldDismiss(touching view: UIView?) -> Bool {
        var current = view
        while let candidate = current {
            if candidate is any UITextInput { return false }
            current = candidate.superview
        }
        return true
    }
}

extension View {
    /// Closes the keyboard on a tap outside the focused field, on every screen and sheet of the window.
    /// Apply once at the root of the app.
    func dismissesKeyboardOnOutsideTap() -> some View {
        background(KeyboardDismissTapInstaller().accessibilityHidden(true))
    }

    /// Lets a form with text fields close the keyboard by scrolling and with a "Done" button, which number
    /// pads do not have on their own. Apply once per screen.
    func dismissibleKeyboard() -> some View {
        scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(String(appLocalized: "Done")) { Keyboard.dismiss() }
                        .fontWeight(.semibold)
                }
            }
    }
}

/// Adds a tap recognizer to the window. It never cancels or delays touches, so controls react to the same tap.
private struct KeyboardDismissTapInstaller: UIViewRepresentable {
    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> WindowObservingView {
        let view = WindowObservingView()
        view.isUserInteractionEnabled = false
        view.recognizer = context.coordinator.recognizer
        return view
    }

    func updateUIView(_ uiView: WindowObservingView, context: Context) {}

    final class WindowObservingView: UIView {
        var recognizer: UITapGestureRecognizer?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let recognizer else { return }
            recognizer.view?.removeGestureRecognizer(recognizer)
            window?.addGestureRecognizer(recognizer)
        }
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        private(set) lazy var recognizer: UITapGestureRecognizer = {
            let recognizer = UITapGestureRecognizer(target: self, action: #selector(handleTap))
            recognizer.cancelsTouchesInView = false
            recognizer.delaysTouchesEnded = false
            recognizer.delegate = self
            return recognizer
        }()

        @objc private func handleTap() {
            Keyboard.dismiss()
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldReceive touch: UITouch
        ) -> Bool {
            Keyboard.shouldDismiss(touching: touch.view)
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }
    }
}
