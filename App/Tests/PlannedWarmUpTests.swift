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

    private func types(_ vm: ActiveWorkoutViewModel, at index: Int = 0) -> [SetType] {
        vm.exercises[index].sets.map(\.type)
    }

    @Test("a workout starts with the same sets as after adding them by hand")
    func startsWithWarmUps() throws {
        let fixture = try makeFixture()
        let store = fixture.store
        let byHand = start(fixture.press.exerciseId, warmUpSets: 0, store: store)
        byHand.addWarmUpSet(exerciseIndex: 0, store: store)
        byHand.addWarmUpSet(exerciseIndex: 0, store: store)

        let planned = start(fixture.press.exerciseId, warmUpSets: 2, store: store)

        #expect(types(planned) == [.warmUp, .warmUp, .working, .working])
        #expect(values(planned.exercises[0]) == values(byHand.exercises[0]))
    }

    @Test("planned warm-up sets do not count as working sets")
    func workingSetCount() throws {
        let fixture = try makeFixture()
        let store = fixture.store
        let vm = start(fixture.press.exerciseId, warmUpSets: 2, store: store)

        #expect(vm.exercises[0].plannedSets == 2)
        #expect(vm.totalWorkingSetCount == 2)
        #expect(vm.workoutLayout().map(\.workingSets) == [2])
    }

    @Test("without a variant the sets are there without a weight")
    func withoutVariant() throws {
        let fixture = try makeFixture()
        let store = fixture.store
        let squat = store.saveExercise(Exercise(name: "Squat"))

        let vm = start(squat.id, warmUpSets: 1, store: store)

        #expect(types(vm) == [.warmUp, .working, .working])
        #expect(vm.exercises[0].sets[0].weight == nil)
        #expect(vm.exercises[0].sets[0].reps == 8)
    }

    @Test("choosing the first variant keeps the number of warm-up sets")
    func firstVariant() throws {
        let fixture = try makeFixture()
        let store = fixture.store
        let squat = store.saveExercise(Exercise(name: "Squat"))
        let vm = start(squat.id, warmUpSets: 1, store: store)
        let variant = store.saveVariant(
            Variant(exerciseId: squat.id, gymAvailability: .allGyms, equipment: "Barbell")
        )

        vm.assignVariant(variant, toExerciseAt: 0, store: store)

        #expect(types(vm) == [.warmUp, .working, .working])
    }

    @Test("open warm-up sets get the values of another variant")
    func followsVariant() throws {
        let fixture = try makeFixture()
        let store = fixture.store
        let vm = start(fixture.press.exerciseId, warmUpSets: 1, store: store)

        vm.refreshVariant(fixture.dumbbells, forExerciseAt: 0, store: store)

        #expect(types(vm) == [.warmUp, .working, .working])
        #expect(vm.exercises[0].sets[0].weight == nil)
    }

    @Test("open warm-up sets get the values of another exercise")
    func followsExercise() throws {
        let fixture = try makeFixture()
        let store = fixture.store
        let byHand = start(fixture.row.exerciseId, warmUpSets: 0, store: store)
        byHand.addWarmUpSet(exerciseIndex: 0, store: store)
        let vm = start(fixture.press.exerciseId, warmUpSets: 1, store: store)

        vm.substituteExercise(at: 0, with: fixture.row.exerciseId, store: store)

        #expect(values(vm.exercises[0]) == values(byHand.exercises[0]))
    }

    @Test("a deleted warm-up set stays away when the variant changes")
    func deletedWithVariant() throws {
        let fixture = try makeFixture()
        let store = fixture.store
        let vm = start(fixture.press.exerciseId, warmUpSets: 2, store: store)
        vm.deleteSet(exerciseIndex: 0, setIndex: 1, store: store)

        vm.refreshVariant(fixture.dumbbells, forExerciseAt: 0, store: store)

        #expect(types(vm) == [.warmUp, .working, .working])
    }

    @Test("a deleted warm-up set stays away when the exercise changes")
    func deletedWithExercise() throws {
        let fixture = try makeFixture()
        let store = fixture.store
        let vm = start(fixture.press.exerciseId, warmUpSets: 2, store: store)
        vm.deleteSet(exerciseIndex: 0, setIndex: 1, store: store)

        vm.substituteExercise(at: 0, with: fixture.row.exerciseId, store: store)

        #expect(types(vm) == [.warmUp, .working, .working])
    }

    @Test("a deleted warm-up set stays away when only the next sets use another variant")
    func deletedWithNextSets() throws {
        let fixture = try makeFixture()
        let store = fixture.store
        let vm = start(fixture.press.exerciseId, warmUpSets: 1, store: store)
        vm.deleteSet(exerciseIndex: 0, setIndex: 0, store: store)

        vm.continueWithVariant(fixture.dumbbells, forExerciseAt: 0, store: store)

        #expect(types(vm) == [.working, .working])
    }

    @Test("undo brings a deleted warm-up set back")
    func undo() throws {
        let fixture = try makeFixture()
        let store = fixture.store
        let vm = start(fixture.press.exerciseId, warmUpSets: 1, store: store)
        let before = vm.exercises[0].sets
        vm.deleteSet(exerciseIndex: 0, setIndex: 0, store: store)

        vm.restoreDeletedSet(store: store)

        #expect(vm.exercises[0].sets == before)
    }

    @Test("a restored warm-up set follows the exercise again")
    func restoredFollows() throws {
        let fixture = try makeFixture()
        let store = fixture.store
        let vm = start(fixture.press.exerciseId, warmUpSets: 1, store: store)
        vm.deleteSet(exerciseIndex: 0, setIndex: 0, store: store)
        vm.restoreDeletedSet(store: store)

        vm.substituteExercise(at: 0, with: fixture.row.exerciseId, store: store)

        #expect(types(vm) == [.warmUp, .working, .working])
    }

    @Test("a logged warm-up set stays as it is when the variant changes")
    func loggedWithVariant() throws {
        let fixture = try makeFixture()
        let store = fixture.store
        let vm = start(fixture.press.exerciseId, warmUpSets: 2, store: store)
        vm.toggleCheckOff(exerciseIndex: 0, setIndex: 0, store: store)
        let logged = vm.exercises[0].sets[0]

        vm.refreshVariant(fixture.dumbbells, forExerciseAt: 0, store: store)

        #expect(types(vm) == [.warmUp, .warmUp, .working, .working])
        #expect(vm.exercises[0].sets[0] == logged)
        #expect(vm.exercises[0].sets[1].weight == nil)
    }

    @Test("a logged warm-up set is not planned again for another exercise")
    func loggedWithExercise() throws {
        let fixture = try makeFixture()
        let store = fixture.store
        let vm = start(fixture.press.exerciseId, warmUpSets: 2, store: store)
        vm.toggleCheckOff(exerciseIndex: 0, setIndex: 0, store: store)
        let logged = vm.exercises[0].sets[0]

        vm.substituteExercise(at: 0, with: fixture.row.exerciseId, store: store)

        #expect(vm.exercises[0].sets == [logged])
        #expect(types(vm, at: 1) == [.warmUp, .working, .working])
    }

    /// An exercise that was last done four weeks ago, so that a lighter start is suggested.
    private func makeExerciseAfterBreak(store: GymStore) -> UUID {
        let squat = store.saveExercise(Exercise(name: "Squat"))
        let variant = store.saveVariant(
            Variant(
                exerciseId: squat.id,
                gymAvailability: .allGyms,
                equipment: "Barbell",
                weightStep: 2.5
            )
        )
        store.saveSession(
            WorkoutSession(
                startedAt: fixedNow.addingTimeInterval(-28 * 86_400),
                exercises: [
                    SessionExercise(
                        variantId: variant.id,
                        sets: [WorkoutSet(type: .working, weight: 100, reps: 10)]
                    )
                ]
            )
        )
        return squat.id
    }

    @Test("open warm-up sets follow a lighter start")
    func followsLighterStart() throws {
        let store = try makeFixture().store
        let squatId = makeExerciseAfterBreak(store: store)
        let byHand = start(squatId, warmUpSets: 0, store: store)
        byHand.applyStagnationReset(exerciseIndex: 0, store: store)
        byHand.addWarmUpSet(exerciseIndex: 0, store: store)
        let vm = start(squatId, warmUpSets: 1, store: store)

        vm.applyStagnationReset(exerciseIndex: 0, store: store)

        #expect(vm.exercises[0].sets.last?.weight == 90)
        #expect(values(vm.exercises[0]) == values(byHand.exercises[0]))
    }

    @Test("an edited warm-up set keeps its weight at a lighter start")
    func keepsEditedWarmUp() throws {
        let store = try makeFixture().store
        let vm = start(makeExerciseAfterBreak(store: store), warmUpSets: 1, store: store)
        vm.exercises[0].sets[0].weight = 20

        vm.applyStagnationReset(exerciseIndex: 0, store: store)

        #expect(vm.exercises[0].sets[0].weight == 20)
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
