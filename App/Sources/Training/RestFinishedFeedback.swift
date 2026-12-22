import SwiftUI
import UIKit

/// Clearly noticeable triple pulse played when a rest ends while the app is open.
@MainActor
enum RestFinishedHaptics {
    private static let pulseCount = 3

    static func play() {
        Task {
            let generator = UINotificationFeedbackGenerator()
            for _ in 0..<pulseCount {
                generator.notificationOccurred(.warning)
                try? await Task.sleep(for: .milliseconds(400))
            }
        }
    }
}

/// Pulses a view a few times when it appears. With Reduce Motion the view stays static.
private struct AttentionPulseModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var trigger = 0

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content
                .phaseAnimator([0, 1, 2, 3, 4, 5], trigger: trigger) { view, phase in
                    view
                        .scaleEffect(phase.isMultiple(of: 2) ? 1 : 1.04)
                        .brightness(phase.isMultiple(of: 2) ? 0 : 0.12)
                } animation: { _ in
                    .easeInOut(duration: 0.25)
                }
                .onAppear { trigger += 1 }
        }
    }
}

extension View {
    func attentionPulse() -> some View {
        modifier(AttentionPulseModifier())
    }
}
