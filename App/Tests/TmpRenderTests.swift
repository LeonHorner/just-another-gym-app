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

    @Test func render() async throws {
        let old = AppLocalization.shared.current
        AppLocalization.shared.update(to: ResolvedLanguage(language: .german, preferredLanguages: ["de"]))
        defer { AppLocalization.shared.update(to: old) }
        let now = Date()
        let store = GymStore(modelContainer: try ModelContainerFactory.makeContainer(inMemory: true), now: { now })
        let gym = try #require(store.addGym(name: "City Gym"))
        let exercises = ["Kniebeuge", "Beinpresse"].map { name in
            let e = store.saveExercise(Exercise(name: name))
            _ = store.saveVariant(Variant(exerciseId: e.id, gymAvailability: .allGyms, equipment: "Langhantel", weightStep: 2.5))
            return PlanExercise(exerciseId: e.id, sets: 3, repRange: .hypertrophy)
        }
        let vm = ActiveWorkoutViewModel.startPlanDay(
            day: TrainingDay(name: "Beine", exercises: exercises), planVersionId: UUID(), gymId: gym.id, store: store)
        for i in 0..<3 {
            vm.updateSet(exerciseIndex: 0, setIndex: i, weight: 90, reps: 8, rir: nil, confirmCheckOff: false, store: store)
        }
        vm.addWarmUpSet(exerciseIndex: 0, store: store)
        vm.toggleCheckOff(exerciseIndex: 0, setIndex: 0, store: store)
        vm.toggleCheckOff(exerciseIndex: 0, setIndex: 1, store: store)

        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        let screen = ActiveWorkoutView(
            viewModel: vm, restTimer: RestTimerController(scheduler: FakeNotificationScheduler()),
            onMinimize: {}, onFinished: { _ in }, onDiscarded: {})
        window.rootViewController = UIHostingController(rootView: screen.environment(store).tint(Color.accentColor))
        window.makeKeyAndVisible()
        try await Task.sleep(for: .seconds(2))
        try await shoot(0)
        window.overrideUserInterfaceStyle = .dark
        try await Task.sleep(for: .seconds(1))
        try await shoot(1)
        window.overrideUserInterfaceStyle = .light
        window.traitOverrides.preferredContentSizeCategory = .accessibilityLarge
        try await Task.sleep(for: .seconds(1))
        try await shoot(2)
        window.isHidden = true
    }
}
