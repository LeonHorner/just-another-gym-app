import SwiftUI
import Testing
import UIKit

@testable import JustAnotherGymApp

@MainActor
@Suite("TmpRender")
struct TmpRenderTests {
    private func state(_ phase: LiveActivityPhase, _ suggestion: String?, long: Bool, lang: String, check: Bool = true) -> RestTimerAttributes.ContentState {
        .init(exerciseName: long ? "Rumänisches Kreuzheben einbeinig" : "Bankdrücken", variantName: long ? "Kurzhantel Technogym" : "Langhantel",
              setLabel: lang == "de" ? "Satz 2/3" : "Set 2/3", targetSummary: check ? "82,5 kg × 8" : "8 Wdh. · Gewicht in App eingeben", suggestionSummary: suggestion,
              completedSets: 4, totalSets: 12, canCheckOff: check, phase: phase, endDate: Date().addingTimeInterval(72), totalSeconds: 120, languageCode: lang)
    }

    @Test func render() async throws {
        let widget = RestTimerLiveActivity()
        var i = 0
        for (scheme, long, lang) in [(UIUserInterfaceStyle.light, false, "de"), (.dark, true, "de"), (.light, true, "en")] {
            let states = [
                state(.resting, "80 kg × 8", long: long, lang: lang), state(.restFinished, "80 kg × 8", long: long, lang: lang),
                state(.ready, "80 kg × 8", long: long, lang: lang), state(.resting, nil, long: long, lang: lang),
                state(.restFinished, nil, long: long, lang: lang), state(.ready, nil, long: long, lang: lang),
                state(.ready, "80 kg × 8", long: long, lang: lang, check: false),
            ]
            let view = VStack(spacing: 12) {
                ForEach(states.indices, id: \.self) { n in
                    widget.lockScreenBanner(state: states[n])
                        .background(widget.backgroundTint(for: states[n].phase))
                        .overlay(alignment: .top) { Rectangle().stroke(.red, lineWidth: 1).frame(height: 160) }
                }
            }
            .frame(width: 361)
            .padding(8)
            .background(Color.gray)
            let host = UIHostingController(rootView: view)
            let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
            let window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 377, height: 1260)
            window.overrideUserInterfaceStyle = scheme
            window.rootViewController = host
            window.isHidden = false
            window.layoutIfNeeded()
            try await Task.sleep(for: .seconds(1))
            let format = UIGraphicsImageRendererFormat()
            format.scale = 2
            let image = UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            try #require(image.jpegData(compressionQuality: 0.8)).write(to: URL(fileURLWithPath: "/tmp/la\(i).jpg"))
            i += 1
        }
    }
}
