import Foundation
import GymCore
import Testing

@testable import JustAnotherGymApp

@MainActor
@Suite("Planned warm-up sets")
struct PlannedWarmUpTests {
    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)

    private struct Fixture {
        let store: GymStore
        let press: Variant
        let dumbbells: Variant
        let row: Variant
    }

    /// The barbell press and the row have a history, the dumbbell press has none.
    private func makeFixture() throws -> Fixture {
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { [fixedNow] in fixedNow }
        )
        let press = store.saveExercise(Exercise(name: "Bench Press"))
        let row = store.saveExercise(Exercise(name: "Row"))
        func variant(_ exercise: Exercise, _ equipment: String) -> Variant {
            store.saveVariant(
                Variant(
                    exerciseId: exercise.id,
                    gymAvailability: .allGyms,
                    equipment: equipment,
                    weightStep: 2.5
                )
            )
        }
        let fixture = Fixture(
            store: store,
            press: variant(press, "Barbell"),
            dumbbells: variant(press, "Dumbbells"),
            row: variant(row, "Cable")
        )
        store.saveSession(
            WorkoutSession(
                startedAt: fixedNow.addingTimeInterval(-86_400),
                exercises: [(fixture.press, 60.0), (fixture.row, 40.0)].map { variant, weight in
                    SessionExercise(
                        variantId: variant.id,
                        sets: [WorkoutSet(type: .working, weight: weight, reps: 10)]
                    )
                }
            )
        )
        return fixture
    }

    private func start(_ exerciseId: UUID, warmUpSets: Int, store: GymStore)
        -> ActiveWorkoutViewModel
    {
        ActiveWorkoutViewModel.startPlanDay(
            day: TrainingDay(
                name: "Push",
                exercises: [
                    PlanExercise(
                        exerciseId: exerciseId,
                        sets: 2,
                        repRange: .hypertrophy,
                        warmUpSets: warmUpSets
                    )
                ]
            ),
            planVersionId: UUID(),
            gymId: nil,
            store: store
        )
    }

    private func values(_ item: ActiveExerciseItem) -> [String] {
        item.sets.map { "\($0.type) \($0.weight ?? 0) \($0.reps ?? 0) \($0.suggestedWeight ?? 0)" }
    }

    @Test("a workout starts with the same sets as after adding them by hand")
    func startsWithWarmUps() throws {
        let fixture = try makeFixture()
        let planned = start(fixture.press.exerciseId, warmUpSets: 2, store: fixture.store)
        let byHand = start(fixture.press.exerciseId, warmUpSets: 0, store: fixture.store)
        #expect(byHand.exercises[0].sets.map(\.type) == [.working, .working])

        byHand.addWarmUpSet(exerciseIndex: 0, store: fixture.store)
        byHand.addWarmUpSet(exerciseIndex: 0, store: fixture.store)

        #expect(values(planned.exercises[0]) == values(byHand.exercises[0]))
        #expect(planned.exercises[0].sets.map(\.type) == [.warmUp, .warmUp, .working, .working])
        #expect(planned.exercises[0].plannedSets == 2)
        #expect(planned.totalWorkingSetCount == 2)
        #expect(planned.workoutLayout().map(\.workingSets) == [2])
    }

    @Test("without a known weight or a variant the sets are still there")
    func withoutKnownWeight() throws {
        let fixture = try makeFixture()
        let squat = fixture.store.saveExercise(Exercise(name: "Squat"))

        let vm = start(squat.id, warmUpSets: 1, store: fixture.store)
        #expect(vm.exercises[0].sets.map(\.type) == [.warmUp, .working, .working])
        #expect(vm.exercises[0].sets[0].weight == nil)
        #expect(vm.exercises[0].sets[0].reps == 8)

        let variant = fixture.store.saveVariant(
            Variant(exerciseId: squat.id, gymAvailability: .allGyms, equipment: "Barbell")
        )
        vm.assignVariant(variant, toExerciseAt: 0, store: fixture.store)
        #expect(vm.exercises[0].sets.map(\.type) == [.warmUp, .working, .working])
    }

    @Test("open warm-up sets follow another variant or exercise, deleted ones stay away")
    func followsVariantAndExercise() throws {
        let fixture = try makeFixture()
        let store = fixture.store
        let vm = start(fixture.press.exerciseId, warmUpSets: 2, store: store)

        vm.deleteSet(exerciseIndex: 0, setIndex: 1, store: store)
        vm.refreshVariant(fixture.dumbbells, forExerciseAt: 0, store: store)
        #expect(vm.exercises[0].sets.map(\.type) == [.warmUp, .working, .working])
        #expect(vm.exercises[0].sets[0].weight == nil)

        vm.substituteExercise(at: 0, with: fixture.row.exerciseId, store: store)
        let byHand = start(fixture.row.exerciseId, warmUpSets: 0, store: store)
        byHand.addWarmUpSet(exerciseIndex: 0, store: store)
        #expect(values(vm.exercises[0]) == values(byHand.exercises[0]))

        vm.deleteSet(exerciseIndex: 0, setIndex: 0, store: store)
        vm.continueWithVariant(fixture.row, forExerciseAt: 0, store: store)
        #expect(vm.exercises[0].sets.map(\.type) == [.working, .working])
    }

    @Test("a deleted warm-up set comes back with undo and then follows the exercise again")
    func undo() throws {
        let fixture = try makeFixture()
        let vm = start(fixture.press.exerciseId, warmUpSets: 1, store: fixture.store)
        let before = vm.exercises[0].sets

        vm.deleteSet(exerciseIndex: 0, setIndex: 0, store: fixture.store)
        vm.restoreDeletedSet(store: fixture.store)
        #expect(vm.exercises[0].sets == before)

        vm.substituteExercise(at: 0, with: fixture.row.exerciseId, store: fixture.store)
        #expect(vm.exercises[0].sets.map(\.type) == [.warmUp, .working, .working])
    }

    @Test("logged warm-up sets are not planned again")
    func loggedWarmUps() throws {
        let fixture = try makeFixture()
        let store = fixture.store
        let vm = start(fixture.press.exerciseId, warmUpSets: 2, store: store)
        vm.toggleCheckOff(exerciseIndex: 0, setIndex: 0, store: store)
        let logged = vm.exercises[0].sets[0]

        // Including the logged set: the open one gets the values of the other variant.
        vm.refreshVariant(fixture.dumbbells, forExerciseAt: 0, store: store)
        #expect(vm.exercises[0].sets.map(\.type) == [.warmUp, .warmUp, .working, .working])
        #expect(vm.exercises[0].sets[0] == logged)
        #expect(vm.exercises[0].sets[1].weight == nil)

        vm.substituteExercise(at: 0, with: fixture.row.exerciseId, store: store)
        #expect(vm.exercises[0].sets == [logged])
        #expect(vm.exercises[1].sets.map(\.type) == [.warmUp, .working, .working])
    }

    @Test("changing only the number makes a new plan version, which keeps it")
    func planEditor() throws {
        let day = TrainingDay(
            name: "Push",
            exercises: [PlanExercise(exerciseId: UUID(), sets: 3, repRange: .hypertrophy)]
        )
        let plan = Plan(name: "Plan", versions: [PlanVersion(createdAt: fixedNow, days: [day])])
        let original = PlanDraft(plan: plan, firstDayName: "Day 1")
        var draft = original
        draft.days[0].exercises[0].warmUpSets = 1

        #expect(draft.needsNewVersion(comparedTo: original))
        let version = draft.version(
            createdAt: fixedNow,
            reasonFallback: "Changed",
            dayFallback: { "Day \($0)" }
        )
        #expect(version.days[0].exercises.map(\.warmUpSets) == [1])
    }
}
