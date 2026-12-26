import Foundation
import Testing

@testable import GymCore

@Suite("Training break")
struct TrainingBreakTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let bench = Exercise(name: "Bench press", primaryMuscles: ["Chest"])
    private let incline = Exercise(name: "Incline press", primaryMuscles: ["chest"])
    private let row = Exercise(name: "Row", primaryMuscles: ["Back"])
    private let custom = Exercise(name: "Custom")
    private let barbell: Variant
    private let machine: Variant
    private let variants: [Variant]

    init() {
        barbell = Variant(exerciseId: bench.id, equipment: "Barbell")
        machine = Variant(exerciseId: bench.id, equipment: "Machine")
        let others = [incline, row, custom].map { Variant(exerciseId: $0.id, equipment: "Bar") }
        variants = [barbell, machine] + others
    }

    private func session(
        _ variant: Variant?,
        hoursAgo: Int,
        type: SetType = .working
    ) throws -> WorkoutSession {
        let variantId = try #require(variant).id
        let set = WorkoutSet(type: type, weight: 60, reps: 10)
        return WorkoutSession(
            startedAt: now.addingTimeInterval(-Double(hoursAgo) * 3600),
            exercises: [SessionExercise(variantId: variantId, sets: [set])]
        )
    }

    private func variant(of exercise: Exercise) -> Variant? {
        variants.last { $0.exerciseId == exercise.id }
    }

    private func trainingBreak(
        of exercise: Exercise,
        _ sessions: [WorkoutSession]
    ) -> TrainingBreak? {
        sessions.trainingBreak(
            ofExercise: exercise.id,
            exercises: [bench, incline, row, custom],
            variants: variants,
            now: now
        )
    }

    @Test("every variant of the exercise counts")
    func anyVariant() throws {
        let sessions = [
            try session(barbell, hoursAgo: 40 * 24), try session(machine, hoursAgo: 30 * 24),
        ]
        #expect(
            trainingBreak(of: bench, sessions) == TrainingBreak(exerciseDays: 30, muscleDays: 30)
        )
    }

    @Test("another exercise for the same primary muscle keeps the muscle trained")
    func sameMuscle() throws {
        let sessions = [
            try session(barbell, hoursAgo: 40 * 24),
            try session(variant(of: incline), hoursAgo: 5 * 24),
            try session(variant(of: row), hoursAgo: 24),
        ]
        #expect(
            trainingBreak(of: bench, sessions) == TrainingBreak(exerciseDays: 40, muscleDays: 5)
        )
    }

    @Test("without primary muscles only the exercise counts")
    func noMuscles() throws {
        let sessions = [
            try session(variant(of: custom), hoursAgo: 40 * 24),
            try session(barbell, hoursAgo: 24),
        ]
        #expect(
            trainingBreak(of: custom, sessions) == TrainingBreak(exerciseDays: 40, muscleDays: 40)
        )
    }

    @Test("the time of day does not matter")
    func roundsDays() throws {
        let later = try session(barbell, hoursAgo: 14 * 24 + 10)
        let earlier = try session(barbell, hoursAgo: 15 * 24 - 10)
        #expect(trainingBreak(of: bench, [later])?.exerciseDays == 14)
        #expect(trainingBreak(of: bench, [earlier])?.exerciseDays == 15)
    }

    @Test("warm-ups and other exercises are no history")
    func noHistory() throws {
        let sessions = [
            try session(barbell, hoursAgo: 24, type: .warmUp),
            try session(variant(of: incline), hoursAgo: 24),
        ]
        #expect(trainingBreak(of: bench, sessions) == nil)
    }
}
