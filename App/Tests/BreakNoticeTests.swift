import Foundation
import GymCore
import SwiftUI
import Testing
import UIKit

@testable import JustAnotherGymApp

@MainActor
@Suite("Training break")
struct BreakNoticeTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    /// Starts a day with two exercises, last done with 100 kg for 10 and 9 repetitions a number of days ago.
    private func startWorkout(
        daysAgo: [Double],
        suggestsWeights: Bool = true
    ) throws -> (ActiveWorkoutViewModel, GymStore) {
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { [now] in now },
            userDefaults: defaults
        )
        store.setSuggestsWeights(suggestsWeights)
        let planned = daysAgo.enumerated().map { index, days in
            let exercise = store.saveExercise(Exercise(name: "Exercise \(index)"))
            let variant = store.saveVariant(
                Variant(
                    exerciseId: exercise.id,
                    gymAvailability: .allGyms,
                    equipment: "Barbell",
                    weightStep: 2.5
                )
            )
            let sets = [10, 9].map { WorkoutSet(type: .working, weight: 100, reps: $0) }
            store.saveSession(
                WorkoutSession(
                    startedAt: now.addingTimeInterval(-days * 86_400),
                    exercises: [SessionExercise(variantId: variant.id, sets: sets)]
                )
            )
            return PlanExercise(
                exerciseId: exercise.id,
                sets: 2,
                repRange: RepRange(min: 8, max: 12)
            )
        }
        let viewModel = ActiveWorkoutViewModel.startPlanDay(
            day: TrainingDay(name: "Upper", exercises: planned),
            planVersionId: UUID(),
            gymId: nil,
            store: store
        )
        return (viewModel, store)
    }

    private func weights(_ viewModel: ActiveWorkoutViewModel) -> [[Double?]] {
        viewModel.exercises.map { $0.sets.map(\.weight) }
    }

    private func reps(_ viewModel: ActiveWorkoutViewModel) -> [[Int?]] {
        viewModel.exercises.map { $0.sets.map(\.reps) }
    }

    @Test("applying to all lowers only exercises after a long break")
    func appliesToAll() throws {
        let (viewModel, store) = try startWorkout(daysAgo: [50, 16])
        #expect(viewModel.showsBreakNotice)
        #expect(weights(viewModel) == [[100, 100], [100, 100]])

        viewModel.applyAllBreakWeights(store: store)

        #expect(weights(viewModel) == [[80, 80], [100, 100]])
        #expect(reps(viewModel) == [[10, 9], [10, 9]])
        #expect(!viewModel.showsBreakNotice)
    }

    @Test("each exercise can be decided on its own")
    func decidesForEach() throws {
        let (viewModel, store) = try startWorkout(daysAgo: [30, 30])

        viewModel.showsBreakNotice = false
        #expect(viewModel.exercises.map(\.openBreakWeight) == [90, 90])
        viewModel.applyStagnationReset(exerciseIndex: 0, store: store)

        #expect(weights(viewModel) == [[90, 90], [100, 100]])
        #expect(viewModel.exercises.map(\.openBreakWeight) == [nil, 90])
    }

    @Test("the current weight can be kept for one exercise")
    func keepsOne() throws {
        let (viewModel, _) = try startWorkout(daysAgo: [30, 30])

        viewModel.dismissStagnation(exerciseIndex: 0)

        #expect(viewModel.exercises.map(\.workingWeight) == [100, 100])
        #expect(viewModel.exercises.map(\.openBreakWeight) == [nil, 90])
    }

    @Test("keeping all weights answers every suggestion")
    func keepsAll() throws {
        let (viewModel, _) = try startWorkout(daysAgo: [30, 30])

        viewModel.keepAllWeightsAfterBreak()

        #expect(weights(viewModel) == [[100, 100], [100, 100]])
        #expect(viewModel.exercises.map(\.openBreakWeight) == [nil, nil])
        #expect(!viewModel.showsBreakNotice)
    }

    @Test("a short break is not asked about")
    func shortBreak() throws {
        let (viewModel, _) = try startWorkout(daysAgo: [16, 7])

        #expect(!viewModel.showsBreakNotice)
        #expect(reps(viewModel) == [[10, 9], [11, 10]])
    }

    @Test("nothing is asked without suggestions")
    func withoutSuggestions() throws {
        let (viewModel, _) = try startWorkout(daysAgo: [50, 50], suggestsWeights: false)

        #expect(!viewModel.showsBreakNotice)
        #expect(weights(viewModel) == [[100, 100], [100, 100]])
    }

    @Test("With the largest text the answers leave the list room to show the weights")
    func answersScrollWithLargeText() async throws {
        let (viewModel, store) = try startWorkout(daysAgo: [30, 30, 30, 30])
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        let sheet = BreakNoticeSheet(viewModel: viewModel)
            .environment(store)
            .dynamicTypeSize(.accessibility5)
        window.rootViewController = UIHostingController(rootView: sheet)
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        // The list appears shortly after the window.
        var list: UIScrollView?
        for _ in 0..<50 where list == nil {
            try await Task.sleep(for: .milliseconds(100))
            window.layoutIfNeeded()
            list = scrollView(in: window)
        }

        let insets = try #require(list).adjustedContentInset
        #expect(insets.bottom < window.bounds.height / 4)
    }

    private func scrollView(in view: UIView) -> UIScrollView? {
        if let list = view as? UIScrollView, list.bounds.height > 0 { return list }
        return view.subviews.lazy.compactMap { self.scrollView(in: $0) }.first
    }
}
