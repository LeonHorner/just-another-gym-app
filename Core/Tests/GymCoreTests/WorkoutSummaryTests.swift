import Foundation
import Testing

@testable import GymCore

@Suite("WorkoutSummaryEngine")
struct WorkoutSummaryTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let variant = Variant(exerciseId: UUID(), equipment: "Machine", weightStep: 2.5)

    private func sets(_ values: [(Double?, Int)]) -> [WorkoutSet] {
        values.map { WorkoutSet(type: .working, weight: $0.0, reps: $0.1) }
    }

    private func session(day: Double, variantId: UUID, _ values: [(Double?, Int)]) -> WorkoutSession
    {
        WorkoutSession(
            startedAt: start.addingTimeInterval(day * 86_400),
            durationSeconds: 3600,
            exercises: [SessionExercise(variantId: variantId, sets: sets(values))]
        )
    }

    /// Improvements of the last entry over all entries before it.
    private func improvements(kind: WeightKind = .absolute, _ history: [[(Double?, Int)]])
        -> [WorkoutImprovement]
    {
        var trained = variant
        trained.weightKind = kind
        let sessions = history.enumerated().map {
            session(day: Double($0.offset), variantId: trained.id, $0.element)
        }
        let summary = WorkoutSummaryEngine.summarize(
            sessions[sessions.count - 1],
            sessions: sessions,
            variants: [trained]
        )
        return summary.exercises[0].improvements
    }

    @Test("counts working sets and tonnage without warm-ups, empty exercises and assistance")
    func keyFigures() {
        let assisted = Variant(
            exerciseId: UUID(),
            equipment: "Assisted Dip Machine",
            weightKind: .assisted
        )
        let skipped = Variant(exerciseId: UUID(), equipment: "Cable")
        let workout = WorkoutSession(
            startedAt: start,
            durationSeconds: 2700,
            exercises: [
                SessionExercise(
                    variantId: variant.id,
                    sets: [WorkoutSet(type: .warmUp, weight: 30, reps: 10)]
                        + sets([(60, 10), (62.5, 8)])
                ),
                SessionExercise(variantId: assisted.id, sets: sets([(25, 10)])),
                SessionExercise(
                    variantId: skipped.id,
                    sets: [WorkoutSet(type: .warmUp, weight: 10, reps: 8)]
                ),
            ]
        )

        let summary = WorkoutSummaryEngine.summarize(
            workout,
            sessions: [workout],
            variants: [variant, assisted, skipped]
        )

        #expect(summary.durationSeconds == 2700)
        #expect(summary.workingSetCount == 3)
        #expect(summary.tonnage == 1100)
        #expect(summary.exercises.map(\.variantId) == [variant.id, assisted.id])
        #expect(summary.improvedExerciseCount == 0)
    }

    @Test("a variant trained for the first time has no improvements and no records")
    func firstSession() {
        let workout = session(day: 0, variantId: variant.id, [(60, 10)])

        let summary = WorkoutSummaryEngine.summarize(workout, sessions: [], variants: [variant])

        #expect(summary.exercises[0].hasPreviousSession == false)
        #expect(summary.exercises[0].improvements.isEmpty)
    }

    @Test("a heavier top set is an improvement and a record when no earlier set was heavier")
    func moreWeight() {
        #expect(
            improvements([[(60, 12), (60, 12)], [(62.5, 8), (62.5, 8)]]) == [
                .moreWeight(from: 60, to: 62.5), .recordWeight(62.5),
            ]
        )
    }

    @Test("a heavier top set below an older best is an improvement but no record")
    func moreWeightWithoutRecord() {
        #expect(
            improvements([[(80, 10)], [(60, 10)], [(62.5, 8)]]) == [.moreWeight(from: 60, to: 62.5)]
        )
    }

    @Test(
        "more repetitions at the same weight are summed over the sets both sessions have",
        arguments: [
            ([10, 9, 8], [10, 10, 9], 2),
            ([10, 9], [10, 9, 9], 0),
            ([10, 9, 8], [11, 8, 8], 0),
            ([10, 9, 8], [10, 10], 1),
        ]
    )
    func moreReps(previous: [Int], current: [Int], gained: Int) {
        // An older session with a higher estimated maximum keeps records out of the comparison.
        let result = improvements([[(80, 10)], previous.map { (60, $0) }, current.map { (60, $0) }])

        #expect(result == (gained > 0 ? [.moreReps(gained)] : []))
    }

    @Test("a higher estimated maximum at the same weight is a record")
    func estimatedMaximumRecord() {
        #expect(improvements([[(60, 10)], [(60, 12)]]) == [.moreReps(2), .recordEstimated1RM(84)])
    }

    @Test("less weight or fewer repetitions are no improvement")
    func decline() {
        #expect(improvements([[(60, 10)], [(57.5, 10)]]).isEmpty)
        #expect(improvements([[(60, 10)], [(60, 9)]]).isEmpty)
        #expect(improvements([[(60, 10)], [(60, 10)]]).isEmpty)
    }

    @Test("less assistance is an improvement and more assistance is not")
    func assisted() {
        #expect(
            improvements(kind: .assisted, [[(25, 10)], [(22.5, 8)]]) == [
                .moreWeight(from: 25, to: 22.5), .recordWeight(22.5),
            ]
        )
        #expect(improvements(kind: .assisted, [[(22.5, 10)], [(25, 10)]]).isEmpty)
        #expect(improvements(kind: .assisted, [[(25, 10)], [(25, 12)]]) == [.moreReps(2)])
    }

    @Test("body weight variants compare repetitions only")
    func bodyweight() {
        #expect(
            improvements(kind: .bodyweight, [[(nil, 8), (nil, 7)], [(nil, 9), (nil, 7)]]) == [
                .moreReps(1), .recordReps(9),
            ]
        )
        #expect(
            improvements(kind: .bodyweight, [[(nil, 12)], [(nil, 8)], [(nil, 9)]]) == [.moreReps(1)]
        )
    }

    @Test("compares only with sessions before the workout")
    func ignoresLaterSessions() {
        let workout = session(day: 1, variantId: variant.id, [(62.5, 8)])
        let sessions = [
            session(day: 2, variantId: variant.id, [(90, 10)]),
            workout,
            session(day: 0, variantId: variant.id, [(60, 8)]),
        ]

        let summary = WorkoutSummaryEngine.summarize(
            workout,
            sessions: sessions,
            variants: [variant]
        )

        #expect(summary.exercises[0].improvements.contains(.moreWeight(from: 60, to: 62.5)))
        #expect(summary.exercises[0].improvements.contains(.recordWeight(62.5)))
        #expect(summary.improvedExerciseCount == 1)
    }
}
