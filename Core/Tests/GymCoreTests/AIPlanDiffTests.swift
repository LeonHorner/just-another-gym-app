import Foundation
import Testing

@testable import GymCore

@Suite("AI plan diff")
struct AIPlanDiffTests {
    private let press = Exercise(name: "Chest Press")
    private let row = Exercise(name: "Cable Row")
    private let squat = Exercise(name: "Squat")

    private func day(_ name: String, _ exercise: Exercise) -> TrainingDay {
        TrainingDay(
            name: name,
            exercises: [PlanExercise(exerciseId: exercise.id, sets: 3, repRange: .hypertrophy)]
        )
    }

    private func proposedDay(_ name: String, _ exercise: Exercise) -> AIPlanProposalDay {
        AIPlanProposalDay(
            name: name,
            exercises: [
                AIPlanProposalExercise(
                    exerciseName: exercise.name,
                    sets: 3,
                    repMin: 8,
                    repMax: 12,
                    reason: "Keep"
                )
            ]
        )
    }

    private func diff(
        _ proposed: [AIPlanProposalDay],
        against current: [TrainingDay],
        exercises: [Exercise]? = nil
    ) -> AIPlanDiff {
        AIPlanProposalValidator.diff(
            proposal: AIPlanProposal(summary: "Review", days: proposed),
            against: PlanVersion(
                createdAt: Date(timeIntervalSince1970: 1_800_000_000),
                days: current
            ),
            exercises: exercises ?? [press, row, squat]
        )
    }

    @Test("days with the same name are compared in their order")
    func comparesRepeatedDayNamesInOrder() {
        let result = diff(
            [proposedDay("Upper", press), proposedDay("Lower", squat), proposedDay("Upper", row)],
            against: [day("Upper", press), day("Lower", squat), day("Upper", row)]
        )

        #expect(result.days.map(\.name) == ["Upper", "Lower", "Upper"])
        #expect(!result.hasChanges)
    }

    @Test("a day name that the proposal repeats once more is a new day")
    func addsRepeatedDayName() {
        let result = diff(
            [proposedDay("Upper", press), proposedDay("Upper", row)],
            against: [day("Upper", press)]
        )

        #expect(result.days.map(\.isNewDay) == [false, true])
        #expect(result.days.first?.changes.map(\.kind) == [.unchanged])
    }

    @Test("a day name that the proposal repeats once less is a removed day")
    func removesRepeatedDayName() {
        let result = diff(
            [proposedDay("Upper", press)],
            against: [day("Upper", press), day("Upper", row)]
        )

        #expect(result.days.map(\.isRemovedDay) == [false, true])
        #expect(result.days.last?.changes.map(\.exerciseName) == ["Cable Row"])
    }

    @Test("day names are compared without case and surrounding spaces")
    func ignoresCaseAndSpacesOfDayNames() {
        let result = diff([proposedDay(" upper ", press)], against: [day("Upper", press)])

        #expect(result.days.map(\.isNewDay) == [false])
        #expect(!result.hasChanges)
    }

    @Test("every day of the diff has its own id")
    func dayIdsAreUnique() {
        let result = diff(
            [proposedDay("Upper", press), proposedDay("Upper", row)],
            against: [day("Upper", press), day("Upper", row)]
        )

        #expect(Set(result.days.map(\.id)).count == 2)
    }

    @Test("an exercise id that exists twice does not stop the diff")
    func toleratesRepeatedExerciseIds() {
        let copy = Exercise(id: press.id, name: "Chest Press")
        let result = diff(
            [proposedDay("Upper", press)],
            against: [day("Upper", press)],
            exercises: [press, copy]
        )

        #expect(!result.hasChanges)
    }
}
