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
        try await Task.sleep(for: .seconds(2))
        try Data().write(to: URL(fileURLWithPath: "/tmp/shot\(n).req"))
        for _ in 0..<240 where !FileManager.default.fileExists(atPath: "/tmp/shot\(n).done") {
            try await Task.sleep(for: .milliseconds(500))
        }
    }

    private func menuButton(in view: UIView, _ label: String) -> UIButton? {
        if let button = view as? UIButton, button.accessibilityLabel == label, button.window != nil {
            return button
        }
        for child in view.subviews {
            if let found = menuButton(in: child, label) { return found }
        }
        return nil
    }

    private func buttons(in view: UIView) -> [String] {
        (view is UIButton ? ["\(view.accessibilityLabel ?? "-") \(view.convert(view.bounds, to: nil))"] : [])
            + view.subviews.flatMap { buttons(in: $0) }
    }

    private func rowButtons(in view: UIView) -> [UIButton] {
        (view as? UIButton).map { $0.bounds.width == 44 ? [$0] : [] } ?? view.subviews.flatMap { rowButtons(in: $0) }
    }

    @Test func render() async throws {
        let old = AppLocalization.shared.current
        AppLocalization.shared.update(to: ResolvedLanguage(language: .german, preferredLanguages: ["de"]))
        defer { AppLocalization.shared.update(to: old) }
        let now = Date(timeIntervalSince1970: 1_798_000_000)
        let store = GymStore(modelContainer: try ModelContainerFactory.makeContainer(inMemory: true), now: { now })
        let ex = ["Bankdrücken", "Schrägbankdrücken", "Trizepsdrücken", "Klimmzüge", "Rudern am Kabel", "Latzug", "Bizepscurls", "Kniebeugen", "Beinpresse"]
            .map { store.saveExercise(Exercise(name: $0)) }
        func pe(_ i: Int, sets: Int = 3, rest: Int = 90, group: Int? = nil) -> PlanExercise {
            PlanExercise(exerciseId: ex[i].id, sets: sets, repRange: .hypertrophy, restSeconds: rest, supersetGroup: group)
        }
        let push = TrainingDay(name: "Push", exercises: [pe(0), pe(1), pe(2)])
        var pull = TrainingDay(name: "Pull", exercises: [pe(3), pe(4), pe(5, group: 1), pe(6, group: 1)])
        let legs = TrainingDay(name: "Beine", exercises: [pe(7), pe(8)])
        let oldPull = TrainingDay(id: pull.id, name: "Rücken", exercises: [pe(4, sets: 4, rest: 120), pe(3), pe(0)])
        var plan = store.createPlan(name: "Push Pull Beine", initialVersion: PlanVersion(createdAt: now.addingTimeInterval(-900_000), reason: "Erster Plan", days: [push, oldPull]))
        _ = store.createPlan(name: "Ganzkörper", initialVersion: PlanVersion(createdAt: now, days: [push]))
        store.setActivePlan(plan.id)
        store.appendPlanVersion(PlanVersion(createdAt: now, reason: "Mehr Rücken", days: [push, pull, legs]), toPlan: plan.id)
        store.skipTrainingDay(push.id, inPlan: plan.id)
        plan = store.activePlan!
        pull = plan.latestVersion!.days[1]

        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        func show(_ view: some View) {
            window.rootViewController = UIHostingController(rootView: view.environment(store))
            window.makeKeyAndVisible()
        }
        show(PlansView())
        try await shoot(0)
        print("TMP buttons \(buttons(in: window))")
        let more = try #require(rowButtons(in: window).max { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX })
        more.performPrimaryAction()
        try await shoot(1)
        show(PlansView().environment(\.runningTrainingDayId, pull.id))
        try await shoot(2)
        show(PlanEditorView(existingPlan: plan))
        try await shoot(3)
        show(PlanEditorView(existingPlan: plan, openItems: PlanEditorOpenItems(dayIds: [pull.id], exercises: [PlanEditorExerciseKey(day: pull, index: 1)])))
        try await shoot(4)
        show(NavigationStack { PlanVersionHistoryView(plan: plan) })
        try await shoot(5)
        show(PlansView().environment(\.dynamicTypeSize, .accessibility3).preferredColorScheme(.dark))
        try await shoot(6)
        window.isHidden = true
    }
}
