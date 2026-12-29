import Foundation
import GymCore
import SwiftUI
import Testing
import UIKit

@testable import JustAnotherGymApp

@MainActor
@Suite("PlanEditorLayout")
struct PlanEditorLayoutTests {
    @Test("The steppers of an exercise do not overlap each other")
    func steppersDoNotOverlap() async throws {
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { Date(timeIntervalSince1970: 1_800_000_000) }
        )
        let exercise = store.saveExercise(Exercise(name: "Bench press"))
        let day = TrainingDay(
            name: "Push",
            exercises: [
                PlanExercise(
                    exerciseId: exercise.id,
                    sets: 3,
                    repRange: .hypertrophy,
                    restSeconds: 90
                )
            ]
        )
        let plan = store.createPlan(
            name: "Plan",
            initialVersion: PlanVersion(createdAt: store.now(), days: [day])
        )
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(
            rootView: PlanEditorView(
                existingPlan: plan,
                openItems: PlanEditorOpenItems(
                    dayIds: [day.id],
                    exercises: [PlanEditorExerciseKey(day: day, index: 0)]
                )
            )
            .environment(store)
        )
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        // The list creates its rows shortly after the window appears.
        var frames: [CGRect] = []
        for _ in 0..<50 where frames.count < 5 {
            try await Task.sleep(for: .milliseconds(100))
            window.layoutIfNeeded()
            frames = stepperFrames(in: window).sorted { $0.minY < $1.minY }
        }

        // Warm-up sets, sets, both ends of the repetition range and rest.
        #expect(frames.count == 5)
        for (upper, lower) in zip(frames, frames.dropFirst()) {
            #expect(upper.maxY <= lower.minY)
        }
    }

    private func stepperFrames(in view: UIView) -> [CGRect] {
        if view is UIStepper { return [view.convert(view.bounds, to: nil)] }
        return view.subviews.flatMap { stepperFrames(in: $0) }
    }
}
