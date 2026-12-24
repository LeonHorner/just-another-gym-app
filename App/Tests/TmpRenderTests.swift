import Foundation
import GymCore
import SwiftUI
import Testing
import UIKit

@testable import JustAnotherGymApp

@MainActor
@Suite("TmpRender")
struct TmpRenderTests {
    private func shoot(_ n: Int) async throws {
        try Data().write(to: URL(fileURLWithPath: "/tmp/shot\(n).req"))
        for _ in 0..<40 where !FileManager.default.fileExists(atPath: "/tmp/shot\(n).done") {
            try await Task.sleep(for: .milliseconds(500))
        }
    }

    private func menuButton(in view: UIView) -> UIButton? {
        if let button = view as? UIButton, button.accessibilityLabel == "Aktiven Plan wechseln" || button.menu != nil,
            button.window != nil, button.convert(button.bounds, to: nil).minY > 110
        {
            return button
        }
        return view.subviews.lazy.compactMap { menuButton(in: $0) }.first
    }

    @Test func render() async throws {
        let old = AppLocalization.shared.current
        AppLocalization.shared.update(to: ResolvedLanguage(language: .german, preferredLanguages: ["de"]))
        defer { AppLocalization.shared.update(to: old) }
        let now = Date(timeIntervalSince1970: 1_798_000_000)
        let store = GymStore(modelContainer: try ModelContainerFactory.makeContainer(inMemory: true), now: { now })
        let exercises = ["Bankdrücken", "Schrägbankdrücken", "Trizepsdrücken", "Kreuzheben", "Bizepscurls"]
            .map { store.saveExercise(Exercise(name: $0)) }
        func day(_ name: String, _ range: Range<Int>) -> TrainingDay {
            TrainingDay(
                name: name,
                exercises: exercises[range].map { PlanExercise(exerciseId: $0.id, sets: 3, repRange: RepRange(min: 8, max: 12), restSeconds: 90) }
            )
        }
        _ = store.createPlan(name: "Push Pull Beine", initialVersion: PlanVersion(createdAt: now, days: [day("Push", 0..<3), day("Pull", 3..<5)]))
        let other = store.createPlan(
            name: "Oberkörper / Unterkörper",
            initialVersion: PlanVersion(createdAt: now, days: [day("Oberkörper", 0..<2), day("Unterkörper", 3..<4)])
        )
        _ = store.createPlan(name: "Ganzkörper", initialVersion: PlanVersion(createdAt: now, days: [day("A", 0..<5)]))

        let host = UIHostingController(rootView: PlansView().environment(store).tint(Color.accentColor))
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = host
        window.makeKeyAndVisible()
        try await Task.sleep(for: .seconds(2))
        try await shoot(0)
        let button = menuButton(in: window)
        print("TMP menu button: \(String(describing: button))")
        button?.performPrimaryAction()
        try await Task.sleep(for: .seconds(2))
        try await shoot(1)
        window.rootViewController?.dismiss(animated: false)
        store.setActivePlan(other.id)
        try await Task.sleep(for: .seconds(2))
        try await shoot(2)
    }
}
