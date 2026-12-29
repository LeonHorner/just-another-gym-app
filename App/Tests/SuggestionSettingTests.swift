import Foundation
import GymCore
import Testing

@testable import JustAnotherGymApp

/// Workouts with the suggestions turned off in the settings.
@MainActor
@Suite("Suggestion setting")
struct SuggestionSettingTests {
    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)
    private let defaults: UserDefaults
    private let store: GymStore

    init() throws {
        defaults = try #require(UserDefaults(suiteName: "suggestions-\(UUID().uuidString)"))
        let now = fixedNow
        store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { now },
            userDefaults: defaults
        )
    }

    private static let lastSession = [
        WorkoutSet(type: .working, weight: 80, reps: 8),
        WorkoutSet(type: .working, weight: 75, reps: 10),
    ]

    /// Three sets of 8 to 12 repetitions. The last session was 80 kg × 8 and 75 kg × 10, so the suggestion is
    /// 80 kg × 9, 75 kg × 11 and 75 kg × 8.
    private func startWorkout(
        last: [WorkoutSet] = lastSession,
        sessions: Int = 1
    ) -> ActiveWorkoutViewModel {
        let exercise = store.saveExercise(Exercise(name: "Bench Press"))
        let variant = store.saveVariant(
            Variant(
                exerciseId: exercise.id,
                gymAvailability: .allGyms,
                equipment: "Barbell",
                weightStep: 2.5
            )
        )
        if !last.isEmpty {
            for daysAgo in 1...sessions {
                store.saveSession(
                    WorkoutSession(
                        startedAt: fixedNow.addingTimeInterval(-Double(daysAgo) * 86_400),
                        exercises: [SessionExercise(variantId: variant.id, sets: last)]
                    )
                )
            }
        }
        let range = RepRange(min: 8, max: 12)
        return ActiveWorkoutViewModel.startPlanDay(
            day: TrainingDay(
                name: "Push",
                exercises: [PlanExercise(exerciseId: exercise.id, sets: 3, repRange: range)]
            ),
            planVersionId: UUID(),
            gymId: nil,
            store: store
        )
    }

    private func values(_ vm: ActiveWorkoutViewModel) -> [String] {
        vm.exercises[0].sets.map { row in
            "\(row.weight.map { "\($0)" } ?? "-") × \(row.reps.map { "\($0)" } ?? "-")"
        }
    }

    private func enter(
        _ vm: ActiveWorkoutViewModel,
        set: Int,
        weight: Double,
        reps: Int,
        log: Bool
    ) {
        vm.updateSet(
            exerciseIndex: 0,
            setIndex: set,
            weight: weight,
            reps: reps,
            rir: nil,
            confirmCheckOff: log,
            store: store
        )
    }

    @Test("is on until it is turned off, and is kept")
    func isStored() throws {
        #expect(store.suggestsWeights)
        store.setSuggestsWeights(false)

        let reopened = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            userDefaults: defaults
        )
        #expect(!reopened.suggestsWeights)
    }

    private static let risingSession = [
        WorkoutSet(type: .working, weight: 50, reps: 12),
        WorkoutSet(type: .working, weight: 60, reps: 10),
    ]

    @Test("a heavier start is suggested until it is turned off, and the choice is kept")
    func heavierStart() throws {
        let vm = startWorkout(last: Self.risingSession)
        #expect(values(vm) == ["60.0 × 10", "60.0 × 10", "60.0 × 8"])
        #expect(vm.exercises[0].rationale == .laterSetWasBetter)

        store.setStartsAtBestSet(false)
        vm.applySuggestionSetting(store: store)

        #expect(values(vm) == ["50.0 × 12", "50.0 × 11", "50.0 × 8"])
        let reopened = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            userDefaults: defaults
        )
        #expect(!reopened.progressionOptions.startsAtBestSet)
    }

    @Test("sets start with the values of the last session")
    func startsWithLastSession() {
        store.setSuggestsWeights(false)
        let vm = startWorkout()

        #expect(values(vm) == ["80.0 × 8", "75.0 × 10", "75.0 × 10"])
        #expect(
            vm.exercises[0].sets.allSatisfy { $0.suggestedWeight == nil && $0.suggestedReps == nil }
        )
    }

    @Test("the values and the previous sets come from the same training day")
    func followsTheTrainingDay() {
        store.setSuggestsWeights(false)
        let exercise = store.saveExercise(Exercise(name: "Bench Press"))
        let variant = store.saveVariant(
            Variant(exerciseId: exercise.id, equipment: "Barbell", weightStep: 2.5)
        )
        let range = RepRange(min: 8, max: 12)
        let day = TrainingDay(
            name: "Push",
            exercises: [PlanExercise(exerciseId: exercise.id, sets: 2, repRange: range)]
        )
        let onDay = WorkoutSet(type: .working, weight: 70, reps: 9)
        let elsewhere = WorkoutSet(type: .working, weight: 80, reps: 11)
        for (dayId, daysAgo, set) in [(day.id, 3.0, onDay), (UUID(), 1.0, elsewhere)] {
            store.saveSession(
                WorkoutSession(
                    planVersionId: UUID(),
                    trainingDayId: dayId,
                    startedAt: fixedNow.addingTimeInterval(-daysAgo * 86_400),
                    exercises: [SessionExercise(variantId: variant.id, sets: [set])]
                )
            )
        }

        let vm = ActiveWorkoutViewModel.startPlanDay(
            day: day,
            planVersionId: UUID(),
            gymId: nil,
            store: store
        )
        #expect(vm.exercises[0].previousSets.map(\.weight) == [70])
        #expect(values(vm) == ["70.0 × 9", "70.0 × 9"])

        // Open sets that were not edited are recognized by the values of the same day.
        store.setSuggestsWeights(true)
        vm.applySuggestionSetting(store: store)
        #expect(vm.exercises[0].sets.allSatisfy { $0.weight == $0.suggestedWeight })
        #expect(vm.exercises[0].previousSets.map(\.weight) == [70])

        let free = ActiveWorkoutViewModel.startFreeWorkout(gymId: nil, store: store)
        free.addExercise(exerciseId: exercise.id, store: store)
        #expect(free.exercises[0].previousSets.map(\.weight) == [80])
    }

    @Test("without history a logged weight is carried forward")
    func carriesForwardWithoutHistory() {
        store.setSuggestsWeights(false)
        let vm = startWorkout(last: [])
        #expect(values(vm) == ["- × 8", "- × 8", "- × 8"])

        enter(vm, set: 0, weight: 60, reps: 10, log: true)

        #expect(values(vm) == ["60.0 × 10", "60.0 × 8", "60.0 × 8"])
    }

    @Test("logging other values leaves the open sets alone")
    func openSetsStay() {
        store.setSuggestsWeights(false)
        let vm = startWorkout()
        vm.addWorkingSet(exerciseIndex: 0, store: store)

        // Fewer repetitions than the target would lower the open sets with suggestions.
        enter(vm, set: 0, weight: 82.5, reps: 5, log: true)

        #expect(values(vm) == ["82.5 × 5", "75.0 × 10", "75.0 × 10", "75.0 × 10"])
        #expect(vm.exercises[0].reductionWeight == nil)
    }

    @Test("the Live Activity offers no suggestion")
    func noSuggestionInLiveActivity() {
        store.setSuggestsWeights(false)
        let vm = startWorkout()
        vm.addWarmUpSet(exerciseIndex: 0, store: store)

        enter(vm, set: 0, weight: 30, reps: 5, log: false)
        #expect(vm.currentLiveActivitySnapshot(store: store).suggestionSummary == nil)
        vm.toggleCheckOff(exerciseIndex: 0, setIndex: 0, store: store)
        enter(vm, set: 1, weight: 82.5, reps: 9, log: false)

        #expect(vm.currentLiveActivitySnapshot(store: store).suggestionSummary == nil)
        #expect(!vm.useSuggestionFromLiveActivity(store: store))
    }

    @Test("no reset is suggested after stagnation")
    func noStagnationReset() {
        let flat = [WorkoutSet(type: .working, weight: 80, reps: 8)]
        #expect(startWorkout(last: flat, sessions: 3).exercises[0].stagnationResetWeight == 72.5)

        store.setSuggestsWeights(false)

        #expect(startWorkout(last: flat, sessions: 3).exercises[0].stagnationResetWeight == nil)
    }

    private static let nearMax = [12, 11, 11].map {
        WorkoutSet(type: .working, weight: 80, reps: $0)
    }

    @Test("a repetition reset changes only the repetitions of open working sets")
    func repetitionReset() {
        let vm = startWorkout(last: Self.nearMax, sessions: 3)
        #expect(vm.exercises[0].stagnationResetReps == [10, 9, 9])
        #expect(vm.exercises[0].stagnationResetWeight == nil)
        vm.addWarmUpSet(exerciseIndex: 0, store: store)
        let warmUp = values(vm)[0]
        vm.toggleCheckOff(exerciseIndex: 0, setIndex: 0, store: store)
        enter(vm, set: 1, weight: 80, reps: 12, log: true)

        vm.applyStagnationReset(exerciseIndex: 0, store: store)

        #expect(values(vm) == [warmUp, "80.0 × 12", "80.0 × 9", "80.0 × 9"])
        #expect(vm.exercises[0].stagnationHandled)
    }

    @Test("a reduced weight comes back after a repetition reset")
    func reductionAfterRepetitionReset() {
        let vm = startWorkout(last: Self.nearMax, sessions: 3)
        enter(vm, set: 0, weight: 80, reps: 5, log: true)
        vm.applyStagnationReset(exerciseIndex: 0, store: store)
        #expect(values(vm) == ["80.0 × 5", "77.5 × 9", "77.5 × 9"])

        enter(vm, set: 0, weight: 80, reps: 10, log: true)

        #expect(values(vm) == ["80.0 × 10", "80.0 × 9", "80.0 × 9"])
    }

    @Test("turning suggestions off and on changes only open sets that were not edited")
    func switchesDuringWorkout() {
        let vm = startWorkout()
        #expect(values(vm) == ["80.0 × 9", "75.0 × 11", "75.0 × 8"])
        enter(vm, set: 0, weight: 80, reps: 9, log: true)
        enter(vm, set: 2, weight: 70, reps: 8, log: false)

        store.setSuggestsWeights(false)
        vm.applySuggestionSetting(store: store)
        #expect(values(vm) == ["80.0 × 9", "75.0 × 10", "70.0 × 10"])

        store.setSuggestsWeights(true)
        vm.applySuggestionSetting(store: store)
        #expect(values(vm) == ["80.0 × 9", "75.0 × 11", "70.0 × 8"])
    }

    @Test("turning suggestions off takes back a lowered weight")
    func takesBackReduction() {
        let vm = startWorkout(last: [8, 10].map(Self.eighty))
        enter(vm, set: 0, weight: 80, reps: 5, log: true)
        #expect(vm.exercises[0].sets[1].weight == 77.5)

        store.setSuggestsWeights(false)
        vm.applySuggestionSetting(store: store)

        #expect(values(vm) == ["80.0 × 5", "80.0 × 10", "80.0 × 10"])
        #expect(vm.exercises[0].reductionWeight == nil)
    }

    private static func eighty(_ reps: Int) -> WorkoutSet {
        WorkoutSet(type: .working, weight: 80, reps: reps)
    }

    @Test("a reduction lowers only sets that were not planned lighter")
    func reductionKeepsLighterSets() {
        let last = [
            Self.eighty(8), Self.eighty(10), WorkoutSet(type: .working, weight: 75, reps: 9),
        ]
        let vm = startWorkout(last: last)

        enter(vm, set: 0, weight: 80, reps: 5, log: true)

        #expect(values(vm) == ["80.0 × 5", "77.5 × 11", "75.0 × 10"])
        #expect(vm.exercises[0].reductionWeight == 77.5)
    }

    @Test("an own value can be changed to the reduced one")
    func ownValueBecomesReducedValue() {
        let vm = startWorkout(last: [8, 8, 8].map(Self.eighty))
        enter(vm, set: 1, weight: 85, reps: 10, log: false)
        enter(vm, set: 0, weight: 80, reps: 5, log: true)
        #expect(values(vm)[1] == "85.0 × 10")

        enter(vm, set: 1, weight: 77.5, reps: 9, log: false)

        #expect(values(vm)[1] == "77.5 × 9")
    }

    @Test("without a set to lower, no reduction is shown")
    func noReductionOfLighterSets() {
        let vm = startWorkout()

        enter(vm, set: 0, weight: 80, reps: 5, log: true)

        #expect(values(vm) == ["80.0 × 5", "75.0 × 11", "75.0 × 8"])
        #expect(vm.exercises[0].reductionWeight == nil)
    }

    @Test(
        "a set added after too few repetitions gets the reduced weight and the lower end of the range"
    )
    func addedSetAfterReduction() {
        let vm = startWorkout(last: [8, 8, 8].map(Self.eighty))
        enter(vm, set: 0, weight: 80, reps: 9, log: true)
        enter(vm, set: 1, weight: 80, reps: 9, log: true)
        enter(vm, set: 2, weight: 82.5, reps: 6, log: true)

        vm.addWorkingSet(exerciseIndex: 0, store: store)
        #expect(values(vm).last == "80.0 × 8")

        enter(vm, set: 2, weight: 80, reps: 6, log: false)
        #expect(values(vm).last == "77.5 × 8")
    }

    @Test("without suggestions an added set repeats the last one, also below the range")
    func addedSetWithoutSuggestions() {
        store.setSuggestsWeights(false)
        let vm = startWorkout(last: [5, 5, 5].map(Self.eighty))

        vm.addWorkingSet(exerciseIndex: 0, store: store)

        #expect(values(vm).last == "80.0 × 5")
    }

    @Test("a weight reset does not raise a set that was planned lighter")
    func resetKeepsLighterSets() {
        let last = [Self.eighty(8), WorkoutSet(type: .working, weight: 70, reps: 8)]
        let vm = startWorkout(last: last, sessions: 3)

        vm.applyStagnationReset(exerciseIndex: 0, store: store)

        #expect(values(vm) == ["72.5 × 9", "70.0 × 9", "70.0 × 8"])
    }

    @Test("another target keeps the values of the last session")
    func targetKeepsValues() {
        store.setSuggestsWeights(false)
        let vm = startWorkout()

        vm.updateTarget(
            exerciseIndex: 0,
            repRange: RepRange(min: 10, max: 15),
            restSeconds: 60,
            store: store
        )

        #expect(values(vm) == ["80.0 × 8", "75.0 × 10", "75.0 × 10"])
        #expect(vm.exercises[0].restSeconds == 60)
    }
}
