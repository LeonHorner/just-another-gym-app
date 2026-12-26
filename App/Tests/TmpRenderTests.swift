import Foundation
import GymCore
import SwiftUI
import Testing
import UIKit

@testable import JustAnotherGymApp

private struct TmpHost: View {
    @Environment(GymStore.self) private var store
    let viewModel: ActiveWorkoutViewModel
    @Bindable var state: TmpState

    var body: some View {
        ActiveWorkoutView(
            viewModel: viewModel,
            restTimer: RestTimerController(scheduler: FakeNotificationScheduler()),
            onMinimize: {},
            onFinished: { _ in },
            onDiscarded: {}
        )
        .sheet(item: $state.variant) {
            MachineSettingsSheet(variant: $0, exerciseName: "Beinstrecker")
        }
    }
}

@Observable
private final class TmpState {
    var variant: Variant?
}

@MainActor
@Suite("TmpRender")
struct TmpRenderTests {
    private func shoot(_ index: Int) async throws {
        try Data().write(to: URL(fileURLWithPath: "/tmp/shot\(index).req"))
        for _ in 0..<400
        where !FileManager.default.fileExists(atPath: "/tmp/shot\(index).done") {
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
        let gym = try #require(store.addGym(name: "Studio"))
        var first: Variant?
        let exercises = [("Beinstrecker", "Machine"), ("Kniebeuge", "Barbell")].map {
            name,
            equipment in
            let exercise = store.saveExercise(Exercise(name: name))
            let variant = store.saveVariant(
                Variant(
                    exerciseId: exercise.id,
                    gymAvailability: .allGyms,
                    equipment: equipment,
                    weightStep: 2.5
                )
            )
            first = first ?? variant
            return PlanExercise(exerciseId: exercise.id, sets: 3, repRange: .hypertrophy)
        }
        let viewModel = ActiveWorkoutViewModel.startPlanDay(
            day: TrainingDay(name: "Beine", exercises: exercises),
            planVersionId: UUID(),
            gymId: gym.id,
            store: store
        )
        let variant = try #require(first)
        let state = TmpState()
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(
            rootView: TmpHost(viewModel: viewModel, state: state).environment(store)
        )
        window.makeKeyAndVisible()
        try await Task.sleep(for: .seconds(6))
        try await shoot(0)
        store.saveSettings("Einstellung: 7, 10", ofVariant: variant.id)
        state.variant = store.snapshot.variants.first { $0.id == variant.id }
        try await Task.sleep(for: .seconds(8))
        try await shoot(1)
        state.variant = nil
        try await Task.sleep(for: .seconds(6))
        try await shoot(2)
    }
}
