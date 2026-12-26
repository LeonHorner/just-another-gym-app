import SwiftUI
import Testing
import UIKit

@testable import JustAnotherGymApp

@MainActor
@Suite("TmpRender")
struct TmpRenderTests {
    private func state(_ phase: LiveActivityPhase, _ label: String, _ target: String, _ suggestion: String?) -> RestTimerAttributes.ContentState {
        .init(exerciseName: "Beinpresse", variantName: "Maschine",
              setLabel: label, targetSummary: target, suggestionSummary: suggestion,
              completedSets: 3, totalSets: 15, canCheckOff: true, phase: phase, endDate: Date().addingTimeInterval(57), totalSeconds: 60, languageCode: "de")
    }

    @Test func render() async throws {
        let widget = RestTimerLiveActivity()
        for (i, scheme) in [UIUserInterfaceStyle.dark, .light].enumerated() {
            let states = [
                state(.ready, "Aufwärmsatz", "60 kg × 8", nil),
                state(.ready, "Aufwärmsatz", "50 kg × 8", "60 kg × 8"),
                state(.ready, "Satz 1/3", "100 kg × 8", nil),
                state(.resting, "Satz 1/3", "100 kg × 8", nil),
            ]
            let view = VStack(spacing: 12) {
                ForEach(states.indices, id: \.self) { n in
                    widget.lockScreenBanner(state: states[n])
                        .background(widget.backgroundTint(for: states[n].phase))
                        .clipShape(RoundedRectangle(cornerRadius: 24))
                }
            }
            .frame(width: 361)
            .padding(8)
            .background(Color.gray)
            let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
            let window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 377, height: 660)
            window.overrideUserInterfaceStyle = scheme
            window.rootViewController = UIHostingController(rootView: view)
            window.isHidden = false
            window.layoutIfNeeded()
            try await Task.sleep(for: .seconds(1))
            let format = UIGraphicsImageRendererFormat()
            format.scale = 2
            let image = UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            try #require(image.jpegData(compressionQuality: 0.85)).write(to: URL(fileURLWithPath: "/tmp/la\(i).jpg"))
        }
    }
}
