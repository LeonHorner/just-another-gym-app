import Foundation
import Testing

@testable import GymCore

@Suite("Exercise history")
struct ExerciseHistoryTests {
    private let exerciseId = UUID()

    private func variant(_ kind: WeightKind = .absolute) -> Variant {
        Variant(exerciseId: exerciseId, equipment: "Machine", weightKind: kind)
    }

    private func session(at seconds: Double, _ exercises: [SessionExercise]) -> WorkoutSession {
        WorkoutSession(startedAt: Date(timeIntervalSince1970: seconds), exercises: exercises)
    }

    private func sets(_ values: (Double?, Int?)...) -> [WorkoutSet] {
        values.map { WorkoutSet(type: .working, weight: $0.0, reps: $0.1) }
    }

    @Test("lists every workout with the variants, newest first, with the working sets only")
    func listsAllWorkouts() {
        let machine = variant()
        let cable = variant()
        let warmUp = WorkoutSet(type: .warmUp, weight: 20, reps: 10)
        let first = session(
            at: 100,
            [SessionExercise(variantId: machine.id, sets: [warmUp] + sets((50, 10), (50, 9)))]
        )
        let second = session(
            at: 200,
            [
                SessionExercise(variantId: UUID(), sets: sets((99, 9))),
                SessionExercise(variantId: cable.id, sets: sets((40, 12))),
            ]
        )
        let onlyWarmUp = session(at: 300, [SessionExercise(variantId: machine.id, sets: [warmUp])])

        let history = [first, onlyWarmUp, second].exerciseHistory(of: [machine, cable])

        #expect(history.map(\.session.id) == [second.id, first.id])
        #expect(history.map(\.variantId) == [cable.id, machine.id])
        #expect(history.map(\.sets) == [sets((40, 12)), sets((50, 10), (50, 9))])
    }

    @Test("a workout with two variants has one entry for each, a repeated variant only one")
    func groupsByVariant() {
        let machine = variant()
        let cable = variant()
        let mixed = session(
            at: 100,
            [
                SessionExercise(variantId: machine.id, sets: sets((50, 10))),
                SessionExercise(variantId: cable.id, sets: sets((40, 12))),
                SessionExercise(variantId: machine.id, sets: sets((45, 12))),
            ]
        )

        let history = [mixed].exerciseHistory(of: [cable, machine])

        #expect(history.map(\.variantId) == [machine.id, cable.id])
        #expect(history.first?.sets == sets((50, 10), (45, 12)))
        #expect(Set(history.map(\.id)).count == 2)
    }

    /// Workouts from the oldest to the newest and the index of the one with the best set.
    struct BestCase: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let kind: WeightKind
        let weights: [Double?]
        let reps: [Int?]
        let best: Int?
    }

    @Test(
        "the best set is marked where it was reached first",
        arguments: [
            BestCase(
                testDescription: "heavier beats more repetitions",
                kind: .absolute,
                weights: [50, 60, 55],
                reps: [15, 8, 12],
                best: 1
            ),
            BestCase(
                testDescription: "more repetitions at the same weight",
                kind: .added,
                weights: [10, 10, 10],
                reps: [8, 9, 9],
                best: 1
            ),
            BestCase(
                testDescription: "less assistance",
                kind: .assisted,
                weights: [30, 20, 25],
                reps: [8, 8, 12],
                best: 1
            ),
            BestCase(
                testDescription: "body weight counts repetitions",
                kind: .bodyweight,
                weights: [nil, nil],
                reps: [12, 11],
                best: 0
            ),
            BestCase(
                testDescription: "sets without weight or repetitions",
                kind: .absolute,
                weights: [nil, 40, 90, 90],
                reps: [20, 10, nil, 0],
                best: 1
            ),
            BestCase(
                testDescription: "no comparable set",
                kind: .absolute,
                weights: [nil, nil],
                reps: [nil, 10],
                best: nil
            ),
            BestCase(
                testDescription: "a single workout",
                kind: .absolute,
                weights: [50],
                reps: [10],
                best: nil
            ),
        ]
    )
    func marksTheBestSet(testCase: BestCase) {
        let machine = variant(testCase.kind)
        let sessions = zip(testCase.weights, testCase.reps).enumerated().map { index, set in
            session(
                at: Double(index),
                [SessionExercise(variantId: machine.id, sets: sets((set.0, set.1)))]
            )
        }

        let history = sessions.exerciseHistory(of: [machine])

        let marked = history.filter { $0.bestSet != nil }
        #expect(marked.map(\.session.id) == (testCase.best.map { [sessions[$0].id] } ?? []))
        #expect(marked.allSatisfy { $0.bestSet == $0.sets.first })
    }

    @Test("every variant has its own best set")
    func bestSetPerVariant() {
        let machine = variant()
        let cable = variant()
        let sessions = [(machine, 80.0), (cable, 30), (machine, 70), (cable, 25)]
            .enumerated().map { index, use in
                session(
                    at: Double(index),
                    [SessionExercise(variantId: use.0.id, sets: sets((use.1, 10)))]
                )
            }

        let history = sessions.exerciseHistory(of: [machine, cable])

        #expect(history.compactMap(\.bestSet?.weight) == [30, 80])
    }

    @Test(
        "splits instructions into steps",
        arguments: [
            ("", []),
            (" \n ", []),
            ("Sit down.", ["Sit down."]),
            ("Set the seat. Sit down! Ready?", ["Set the seat.", "Sit down!", "Ready?"]),
            ("Setz dich hin. Über den Kopf.", ["Setz dich hin.", "Über den Kopf."]),
            // Abbreviations and numbers do not end a sentence.
            (
                "Griff z. B. Untergriff, ca. 2.5 cm breit.",
                ["Griff z. B. Untergriff, ca. 2.5 cm breit."]
            ),
            ("Seat 4. Pull down.", ["Seat 4.", "Pull down."]),
            // Own texts decide with their lines. Markers would repeat the number of the step.
            (
                "1. Seat 4. Pad 2\n\n2) Pull\n- Breathe\n• Rest",
                ["Seat 4. Pad 2", "Pull", "Breathe", "Rest"]
            ),
            ("One line\n", ["One line"]),
            ("2.5 cm up\n10 reps", ["2.5 cm up", "10 reps"]),
        ]
    )
    func splitsInstructions(text: String, steps: [String]) {
        #expect(ExerciseInstructions.steps(in: text) == steps)
    }
}
