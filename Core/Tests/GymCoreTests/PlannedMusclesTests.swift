import Foundation
import Testing

@testable import GymCore

@Suite("Planned muscles")
struct PlannedMusclesTests {
    private let benchPress = Exercise(
        name: "Bench Press",
        primaryMuscles: ["Chest"],
        secondaryMuscles: ["Triceps", "Front Delts"]
    )
    private let pushdown = Exercise(name: "Pushdown", primaryMuscles: ["Triceps"])
    private let row = Exercise(
        name: "Row",
        primaryMuscles: ["Back"],
        secondaryMuscles: ["Biceps"]
    )
    private let unlabeled = Exercise(name: "Stretching")

    private var library: [Exercise] { [benchPress, pushdown, row, unlabeled] }

    private func planned(
        _ exercise: Exercise,
        sets: Int,
        warmUpSets: Int = 0,
        superset: Int? = nil
    ) -> PlanExercise {
        PlanExercise(
            exerciseId: exercise.id,
            sets: sets,
            repRange: .hypertrophy,
            supersetGroup: superset,
            warmUpSets: warmUpSets
        )
    }

    private func muscles(_ exercises: PlanExercise...) -> [PlannedMuscle] {
        TrainingDay(name: "Day", exercises: exercises).plannedMuscles(exercises: library)
    }

    @Test("primary muscles count fully, secondary muscles half, warm-up sets not at all")
    func weighting() {
        #expect(
            muscles(planned(benchPress, sets: 3, warmUpSets: 2)) == [
                PlannedMuscle(muscle: "Chest", workingSets: 3, isPrimary: true),
                PlannedMuscle(muscle: "Front Delts", workingSets: 1.5, isPrimary: false),
                PlannedMuscle(muscle: "Triceps", workingSets: 1.5, isPrimary: false),
            ]
        )
    }

    @Test("exercises for the same muscle add up, and one primary exercise makes it primary")
    func sameMuscle() {
        let expected = [
            PlannedMuscle(muscle: "Triceps", workingSets: 5.5, isPrimary: true),
            PlannedMuscle(muscle: "Chest", workingSets: 3, isPrimary: true),
            PlannedMuscle(muscle: "Front Delts", workingSets: 1.5, isPrimary: false),
        ]
        #expect(muscles(planned(benchPress, sets: 3), planned(pushdown, sets: 4)) == expected)
        #expect(muscles(planned(pushdown, sets: 4), planned(benchPress, sets: 3)) == expected)
    }

    @Test("exercises of a superset count like single ones")
    func superset() {
        #expect(
            muscles(planned(row, sets: 3, superset: 1), planned(pushdown, sets: 3, superset: 1))
                == muscles(planned(row, sets: 3), planned(pushdown, sets: 3))
        )
        #expect(
            muscles(planned(row, sets: 3, superset: 1), planned(pushdown, sets: 3, superset: 1))
                .map(\.muscle) == ["Back", "Triceps", "Biceps"]
        )
    }

    @Test("a muscle listed as primary and secondary, or twice, counts once as primary")
    func repeatedMuscle() {
        let exercise = Exercise(
            name: "Imported",
            primaryMuscles: ["Chest", "Chest"],
            secondaryMuscles: ["Chest", "Triceps", "Triceps"]
        )
        let day = TrainingDay(name: "Day", exercises: [planned(exercise, sets: 2)])
        #expect(
            day.plannedMuscles(exercises: [exercise]) == [
                PlannedMuscle(muscle: "Chest", workingSets: 2, isPrimary: true),
                PlannedMuscle(muscle: "Triceps", workingSets: 1, isPrimary: false),
            ]
        )
    }

    @Test("without exercises, muscles or working sets nothing is trained")
    func nothing() {
        #expect(muscles().isEmpty)
        #expect(muscles(planned(unlabeled, sets: 3)).isEmpty)
        #expect(muscles(planned(row, sets: 0)).isEmpty)
        #expect(muscles(planned(Exercise(name: "Deleted"), sets: 3)).isEmpty)
        #expect(PlanVersion(createdAt: .distantPast).plannedMuscles(exercises: library).isEmpty)
    }

    @Test("the plan adds up all days, including an empty one")
    func wholePlan() {
        let version = PlanVersion(
            createdAt: .distantPast,
            days: [
                TrainingDay(name: "Push", exercises: [planned(benchPress, sets: 3)]),
                TrainingDay(name: "Rest"),
                TrainingDay(
                    name: "Arms",
                    exercises: [planned(pushdown, sets: 2), planned(benchPress, sets: 1)]
                ),
            ]
        )
        #expect(
            version.plannedMuscles(exercises: library) == [
                PlannedMuscle(muscle: "Chest", workingSets: 4, isPrimary: true),
                PlannedMuscle(muscle: "Triceps", workingSets: 4, isPrimary: true),
                PlannedMuscle(muscle: "Front Delts", workingSets: 2, isPrimary: false),
            ]
        )
    }
}
