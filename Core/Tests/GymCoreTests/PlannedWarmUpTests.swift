import Foundation
import Testing

@testable import GymCore

@Suite("Planned warm-up sets")
struct PlannedWarmUpTests {
    private let bench = Exercise(name: "Bench Press")
    private let row = Exercise(name: "Row")

    private func planned(_ exercise: Exercise, warmUpSets: Int) -> PlanExercise {
        PlanExercise(
            exerciseId: exercise.id,
            sets: 3,
            repRange: .hypertrophy,
            warmUpSets: warmUpSets
        )
    }

    @Test("the number survives a backup")
    func backup() throws {
        let exercise = planned(bench, warmUpSets: 2)

        let encoded = try JSONEncoder().encode(exercise)

        #expect(try JSONDecoder().decode(PlanExercise.self, from: encoded) == exercise)
    }

    @Test("the number is 0 in a backup without it")
    func olderBackup() throws {
        let legacy = Data(
            #"{"exerciseId":"\#(bench.id.uuidString)","sets":3,"repRange":{"min":8,"max":12}}"#.utf8
        )

        let decoded = try JSONDecoder().decode(PlanExercise.self, from: legacy)

        #expect(decoded == planned(bench, warmUpSets: 0))
    }

    @Test(
        "an imported proposal keeps the number of every exercise that stays",
        arguments: [
            // The same day: names in any case, repeated in their order, new ones get 0.
            ("push", ["bench press", "Bench Press"], [2, 0]),
            ("Push", ["Bench Press", "Curl"], [2, 0]),
            // A renamed day and an exercise moved to another one.
            ("Upper", ["Row"], [3]),
            ("Pull", ["Row"], [3]),
            // More entries than planned before.
            ("Pull", ["Bench Press", "Bench Press"], [1, 0]),
        ]
    )
    func proposal(day: String, exercises: [String], expected: [Int]) throws {
        let current = PlanVersion(
            createdAt: Date(timeIntervalSince1970: 0),
            days: [
                TrainingDay(name: "Pull", exercises: [planned(bench, warmUpSets: 1)]),
                TrainingDay(
                    name: "Push",
                    exercises: [
                        planned(bench, warmUpSets: 2), planned(row, warmUpSets: 3),
                        planned(bench, warmUpSets: 0),
                    ]
                ),
            ]
        )

        #expect(try warmUpSets(on: day, exercises, current) == expected)
    }

    @Test("an imported proposal has no warm-up sets without a plan before")
    func proposalWithoutPlan() throws {
        #expect(try warmUpSets(on: "Push", ["Bench Press"], nil) == [0])
    }

    @Test("an imported proposal matches days with the same name in their order")
    func proposalWithRepeatedDays() throws {
        let current = PlanVersion(
            createdAt: Date(timeIntervalSince1970: 0),
            days: [1, 2].map {
                TrainingDay(name: "Upper", exercises: [planned(bench, warmUpSets: $0)])
            }
        )

        #expect(try warmUpSets(on: "Upper", ["Bench Press"], current, dayCount: 2) == [1, 2])
    }

    private func warmUpSets(
        on day: String,
        _ names: [String],
        _ current: PlanVersion?,
        dayCount: Int = 1
    ) throws -> [Int] {
        let exercises = names.map {
            #"{"exerciseName":"\#($0)","sets":3,"repMin":8,"repMax":12,"reason":"Keep"}"#
        }.joined(separator: ",")
        let days = Array(
            repeating: #"{"name":"\#(day)","exercises":[\#(exercises)]}"#,
            count: dayCount
        ).joined(separator: ",")
        let proposal = try AIPlanProposalValidator.parseAndValidate(
            #"{"formatVersion":1,"summary":"New","days":[\#(days)]}"#
        )
        let applied = AIPlanProposalValidator.apply(
            proposal: proposal,
            to: current,
            existingExercises: [bench, row],
            createdAt: Date(timeIntervalSince1970: 60)
        )
        return applied.planVersion.days.flatMap(\.exercises).map(\.warmUpSets)
    }
}
