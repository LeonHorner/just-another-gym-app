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
        if let button = view as? UIButton {
            print("TMP button \(button.accessibilityLabel ?? "-") menu: \(button.menu != nil) \(button.convert(button.bounds, to: nil))")
            if button.convert(button.bounds, to: nil).minX > 300 { return button }
        }
        for child in view.subviews { if let found = menuButton(in: child) { return found } }
        return nil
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

        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert
        window.rootViewController = UIHostingController(rootView: PageHost(planId: other.id).environment(store).tint(Color.accentColor))
        window.makeKeyAndVisible()
        try await Task.sleep(for: .seconds(2))
        try await shoot(0)
        menuButton(in: window)?.performPrimaryAction()
        try await Task.sleep(for: .seconds(2))
        try await shoot(1)
        window.rootViewController = UIHostingController(rootView: PlanEditorView(existingPlan: store.activePlan).environment(store).tint(Color.accentColor))
        try await Task.sleep(for: .seconds(2))
        func scrollView(_ view: UIView) -> UIScrollView? {
            if let list = view as? UICollectionView { return list }
            for child in view.subviews { if let found = scrollView(child) { return found } }
            return nil
        }
        scrollView(window)?.setContentOffset(CGPoint(x: 0, y: 330), animated: false)
        try await Task.sleep(for: .seconds(1))
        try await shoot(2)
    }
}

private struct PageHost: View {
    let planId: UUID
    var body: some View {
        NavigationStack(path: .constant([planId])) {
            AllPlansView().navigationDestination(for: UUID.self) { PlanDetailView(planId: $0) }
        }
    }
}
