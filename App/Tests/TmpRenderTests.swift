import Foundation
import GymCore
import SwiftUI
import Testing
import UIKit

@testable import JustAnotherGymApp

private struct WithSheet<Content: View>: View {
    let content: Content
    @State private var shown = true
    var body: some View {
        content.sheet(isPresented: $shown) {
            ExerciseRestSheet(exerciseName: "Bankdrücken", seconds: 150) { _ in }
        }
    }
}

@MainActor
@Suite("TmpRender")
struct TmpRenderTests {
    private func shoot(_ n: Int, _ view: some View) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        try await Task.sleep(for: .seconds(3))
        try Data().write(to: URL(fileURLWithPath: "/tmp/shot\(n).req"))
        for _ in 0..<60 where !FileManager.default.fileExists(atPath: "/tmp/shot\(n).done") {
            try await Task.sleep(for: .milliseconds(500))
        }
        window.isHidden = true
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
        let press = store.saveExercise(
            Exercise(
                name: "Bankdrücken",
                primaryMuscles: ["Chest"],
                secondaryMuscles: ["Triceps"],
                defaultRestSeconds: 150
            )
        )
        let raise = store.saveExercise(Exercise(name: "Seitheben", primaryMuscles: ["Side Delts"]))
        for exercise in [press, raise] {
            store.saveVariant(
                Variant(exerciseId: exercise.id, gymAvailability: .allGyms, equipment: "Barbell")
            )
        }
        let day = TrainingDay(
            name: "Push",
            exercises: [
                PlanExercise(exerciseId: press.id, sets: 3, repRange: .hypertrophy),
                PlanExercise(
                    exerciseId: raise.id,
                    sets: 3,
                    repRange: .hypertrophy,
                    restSeconds: 60
                ),
            ]
        )
        let plan = store.createPlan(
            name: "Push Pull Beine",
            initialVersion: PlanVersion(createdAt: now, days: [day])
        )
        func workout() -> some View {
            let viewModel = ActiveWorkoutViewModel.startPlanDay(
                day: day,
                planVersionId: UUID(),
                gymId: nil,
                store: store
            )
            return ActiveWorkoutView(
                viewModel: viewModel,
                restTimer: RestTimerController(scheduler: FakeNotificationScheduler()),
                onMinimize: {},
                onFinished: { _ in },
                onDiscarded: {}
            )
            .environment(store)
        }
        try await shoot(0, ExerciseFormView(exercise: press).environment(store))
        try await shoot(
            1,
            PlanEditorView(
                existingPlan: plan,
                openItems: PlanEditorOpenItems(
                    dayIds: [day.id],
                    exercises: [
                        PlanEditorExerciseKey(day: day, index: 0),
                        PlanEditorExerciseKey(day: day, index: 1),
                    ]
                )
            )
            .environment(store)
        )
        try await shoot(2, workout())
        try await shoot(3, WithSheet(content: workout()))
        try await shoot(4, workout().dynamicTypeSize(.xxxLarge))
    }
}
