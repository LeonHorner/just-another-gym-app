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
        for _ in 0..<60 where !FileManager.default.fileExists(atPath: "/tmp/shot\(n).done") {
            try await Task.sleep(for: .milliseconds(500))
        }
    }

    @Test func render() async throws {
        let old = AppLocalization.shared.current
        AppLocalization.shared.update(
            to: ResolvedLanguage(language: .german, preferredLanguages: ["de"])
        )
        defer { AppLocalization.shared.update(to: old) }
        let now = Date(timeIntervalSince1970: 1_798_000_000)
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { now }
        )
        func e(_ name: String, _ primary: String, _ secondary: String...) -> PlanExercise {
            let exercise = store.saveExercise(
                Exercise(name: name, primaryMuscles: [primary], secondaryMuscles: secondary)
            )
            return PlanExercise(
                exerciseId: exercise.id,
                sets: 3,
                repRange: .hypertrophy,
                restSeconds: 90
            )
        }
        let pull = TrainingDay(
            name: "Pull",
            exercises: [
                e("Klimmzüge", "Back", "Biceps", "Rear Delts"),
                e("Rudern sitzend", "Back", "Biceps", "Rear Delts"),
                e("Face Pulls", "Rear Delts", "Back", "Traps"),
                e("Bizepscurls", "Biceps", "Forearms"),
            ]
        )
        let push = TrainingDay(
            name: "Push",
            exercises: [
                e("Bankdrücken", "Chest", "Triceps", "Front Delts"),
                e("Seitheben", "Side Delts", "Traps"),
            ]
        )
        let legs = TrainingDay(
            name: "Beine",
            exercises: [e("Beinpresse", "Quads", "Glutes", "Adductors")]
        )
        let plan = store.createPlan(
            name: "Push Pull Beine",
            initialVersion: PlanVersion(createdAt: now, days: [pull, push, legs])
        )
        let version = try #require(plan.latestVersion)
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.makeKeyAndVisible()
        func show(_ view: some View, dark: Bool = false, large: Bool = false) {
            window.overrideUserInterfaceStyle = dark ? .dark : .light
            window.rootViewController = UIHostingController(
                rootView: view.environment(store).tint(Color.accentColor)
                    .dynamicTypeSize(large ? .accessibility3 : .large)
            )
        }
        show(PlansView())
        try await shoot(0)
        show(NavigationStack { PlanMusclesView(version: version) })
        try await shoot(1)
        show(NavigationStack { PlanMusclesView(version: version, dayId: version.days[0].id) })
        try await shoot(2)
        show(
            NavigationStack { PlanMusclesView(version: version, dayId: version.days[0].id) },
            dark: true
        )
        try await shoot(3)
        show(PlansView(), large: true)
        try await shoot(4)
        show(
            NavigationStack { PlanMusclesView(version: version, dayId: version.days[2].id) },
            large: true
        )
        try await shoot(5)
    }
}
