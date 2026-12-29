import Foundation
import GymCore
import SwiftUI
import Testing
import UIKit

@testable import JustAnotherGymApp

/// Runs the real workout screen, because SwiftUI can update a page before the screen around it.
/// Reading outside of a list ends the whole test run, so reaching the end is part of what is tested.
@MainActor
@Suite("ActiveWorkoutLayout")
struct ActiveWorkoutLayoutTests {
    private func makeWorkout() throws -> (GymStore, ActiveWorkoutViewModel) {
        let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { fixedNow }
        )
        let gym = try #require(store.addGym(name: "Main"))
        let exercises = ["Chest Press", "Cable Row"].map { name in
            let exercise = store.saveExercise(Exercise(name: name))
            _ = store.saveVariant(
                Variant(
                    exerciseId: exercise.id,
                    gymAvailability: .allGyms,
                    equipment: "Machine",
                    weightStep: 2.5
                )
            )
            return PlanExercise(exerciseId: exercise.id, sets: 2, repRange: .hypertrophy)
        }
        let day = TrainingDay(name: "Upper", exercises: exercises)
        return (
            store,
            ActiveWorkoutViewModel.startPlanDay(
                day: day,
                planVersionId: UUID(),
                gymId: gym.id,
                store: store
            )
        )
    }

    private func show(_ viewModel: ActiveWorkoutViewModel, store: GymStore) async throws -> UIWindow
    {
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        let screen = ActiveWorkoutView(
            viewModel: viewModel,
            restTimer: RestTimerController(scheduler: FakeNotificationScheduler()),
            onMinimize: {},
            onFinished: { _ in },
            onDiscarded: {}
        )
        window.rootViewController = UIHostingController(rootView: screen.environment(store))
        window.makeKeyAndVisible()
        try await settle(window)
        return window
    }

    private func settle(_ window: UIWindow) async throws {
        for _ in 0..<5 {
            try await Task.sleep(for: .milliseconds(100))
            window.layoutIfNeeded()
        }
    }

    @Test("A working set can be added after every set of the exercise was logged")
    func addsWorkingSetAfterLoggingAll() async throws {
        let (store, viewModel) = try makeWorkout()
        for set in 0..<2 {
            viewModel.updateSet(
                exerciseIndex: 0,
                setIndex: set,
                weight: 60,
                reps: 10,
                rir: nil,
                confirmCheckOff: true,
                store: store
            )
        }
        let window = try await show(viewModel, store: store)
        defer { window.isHidden = true }

        viewModel.addWorkingSet(exerciseIndex: 0, store: store)
        try await settle(window)

        #expect(viewModel.nextUnloggedSetIndex(for: 0) == 2)
    }

    @Test("The last exercise can be removed while it is shown")
    func removesShownLastExercise() async throws {
        let (store, viewModel) = try makeWorkout()
        viewModel.selectedExerciseIndex = 1
        let window = try await show(viewModel, store: store)
        defer { window.isHidden = true }

        viewModel.removeExercise(at: 1)
        try await settle(window)

        #expect(viewModel.exercises.count == 1)
        #expect(viewModel.selectedExerciseIndex == 0)
    }
}
