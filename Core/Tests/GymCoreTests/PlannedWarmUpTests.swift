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

    @Test("the number survives a backup and is 0 in older ones")
    func backup() throws {
        let exercise = planned(bench, warmUpSets: 2)
        let encoded = try JSONEncoder().encode(exercise)
        #expect(try JSONDecoder().decode(PlanExercise.self, from: encoded) == exercise)

        let legacy = Data(
            #"{"exerciseId":"\#(bench.id.uuidString)","sets":3,"repRange":{"min":8,"max":12}}"#.utf8
        )
        #expect(
            try JSONDecoder().decode(PlanExercise.self, from: legacy)
                == planned(bench, warmUpSets: 0)
        )
    }

    @Test("an imported proposal keeps the number of every exercise that stays")
    func proposal() throws {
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

        #expect(try warmUpSets(on: "push", ["bench press", "Bench Press"], current) == [2, 0])
        #expect(try warmUpSets(on: "Push", ["Bench Press", "Curl"], current) == [2, 0])
        // Renamed days and moved exercises.
        #expect(try warmUpSets(on: "Upper", ["Row"], current) == [3])
        #expect(try warmUpSets(on: "Pull", ["Row"], current) == [3])
        // More entries than planned before, and no plan at all.
        #expect(try warmUpSets(on: "Pull", ["Bench Press", "Bench Press"], current) == [1, 0])
        #expect(try warmUpSets(on: "Push", ["Bench Press"], nil) == [0])

        // Days with the same name are matched in their order.
        let upper = PlanVersion(
            createdAt: current.createdAt,
            days: [1, 2].map {
                TrainingDay(name: "Upper", exercises: [planned(bench, warmUpSets: $0)])
            }
        )
        #expect(try warmUpSets(on: "Upper", ["Bench Press"], upper, dayCount: 2) == [1, 2])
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
