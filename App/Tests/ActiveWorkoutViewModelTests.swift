import Foundation
import GymCore
import Testing

@testable import JustAnotherGymApp

@MainActor
@Suite("ActiveWorkoutViewModel")
struct ActiveWorkoutViewModelTests {
    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeFixture() throws -> (GymStore, Gym, Exercise, Exercise, Variant, Variant) {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let store = GymStore(modelContainer: container, now: { fixedNow })
        let gym = try #require(store.addGym(name: "Main"))
        let press = store.saveExercise(Exercise(name: "Chest Press", primaryMuscles: ["Chest"]))
        let row = store.saveExercise(Exercise(name: "Cable Row", primaryMuscles: ["Back"]))
        let pressVar = store.saveVariant(
            Variant(
                exerciseId: press.id,
                gymAvailability: .selectedGyms,
                gymIds: [gym.id],
                equipment: "Machine",
                weightStep: 2.5
            )
        )
        let rowVar = store.saveVariant(
            Variant(
                exerciseId: row.id,
                gymAvailability: .allGyms,
                equipment: "Cable",
                weightStep: 5.0
            )
        )
        // Seed one previous session so suggestions and Rule 4 reduction work.
        let prev = WorkoutSession(
            startedAt: fixedNow.addingTimeInterval(-3 * 86_400),
            exercises: [
                SessionExercise(
                    variantId: pressVar.id,
                    sets: [
                        WorkoutSet(type: .working, weight: 60, reps: 10),
                        WorkoutSet(type: .working, weight: 60, reps: 10),
                    ]
                )
            ]
        )
        store.saveSession(prev)
        return (store, gym, press, row, pressVar, rowVar)
    }

    @Test("sequential check-off blocks skipping ahead and enables unchecking")
    func sequentialCheckOff() throws {
        let (store, gym, press, _, _, _) = try makeFixture()
        let day = TrainingDay(
            name: "Push",
            exercises: [PlanExercise(exerciseId: press.id, sets: 2, repRange: .hypertrophy)]
        )
        let vm = ActiveWorkoutViewModel.startPlanDay(
            day: day,
            planVersionId: UUID(),
            gymId: gym.id,
            store: store
        )

        #expect(vm.canCheckOff(exerciseIndex: 0, setIndex: 0) == true)
        #expect(vm.canCheckOff(exerciseIndex: 0, setIndex: 1) == false)

        vm.toggleCheckOff(exerciseIndex: 0, setIndex: 1, store: store)  // ignored
        #expect(vm.exercises[0].sets[1].isCompleted == false)

        vm.toggleCheckOff(exerciseIndex: 0, setIndex: 0, store: store)
        #expect(vm.exercises[0].sets[0].isCompleted == true)
        #expect(vm.canCheckOff(exerciseIndex: 0, setIndex: 1) == true)

        vm.toggleCheckOff(exerciseIndex: 0, setIndex: 1, store: store)
        #expect(vm.canDiscard == false)
    }

    @Test("A completed plan workout can be discarded again after a set or an exercise was added")
    func discardAfterAddingToCompletedWorkout() throws {
        let (store, gym, press, row, _, _) = try makeFixture()
        let day = TrainingDay(
            name: "Push",
            exercises: [PlanExercise(exerciseId: press.id, sets: 1, repRange: .hypertrophy)]
        )
        func completedWorkout() -> ActiveWorkoutViewModel {
            let vm = ActiveWorkoutViewModel.startPlanDay(
                day: day,
                planVersionId: UUID(),
                gymId: gym.id,
                store: store
            )
            vm.toggleCheckOff(exerciseIndex: 0, setIndex: 0, store: store)
            return vm
        }

        let withSet = completedWorkout()
        #expect(withSet.canDiscard == false)
        withSet.addWorkingSet(exerciseIndex: 0, store: store)
        #expect(withSet.canDiscard == true)

        let withExercise = completedWorkout()
        withExercise.addExercise(exerciseId: row.id, store: store)
        #expect(withExercise.canDiscard == true)

        withExercise.toggleSkip(exerciseIndex: 1)
        #expect(withExercise.canDiscard == false)
    }

    @Test("suggestions at a gym in pounds can be loaded there and keep the history in kilograms")
    func suggestionsInGymUnit() throws {
        let (store, gym, press, _, _, _) = try makeFixture()
        store.setWeightUnit(.lb, ofGym: gym.id)
        let day = TrainingDay(
            name: "Push",
            exercises: [PlanExercise(exerciseId: press.id, sets: 2, repRange: .hypertrophy)]
        )
        let vm = ActiveWorkoutViewModel.startPlanDay(
            day: day,
            planVersionId: UUID(),
            gymId: gym.id,
            store: store
        )

        let shown = vm.exercises[0].sets.map {
            AppFormatting.formatSignedWeightCell($0.weight, kind: .absolute, unit: .lb)
        }
        #expect(shown == ["130", "130"])  // 60 kg are 132.3 lb, the step is 5 lb.
        #expect(store.snapshot.sessions.first?.exercises.first?.sets.first?.weight == 60)
    }

    @Test("Rule 4 live reduction lowers remaining unlogged sets when reps fall below repMin")
    func rule4Reduction() throws {
        let (store, gym, press, _, _, _) = try makeFixture()
        let day = TrainingDay(
            name: "Push",
            exercises: [PlanExercise(exerciseId: press.id, sets: 2, repRange: .hypertrophy)]
        )
        let vm = ActiveWorkoutViewModel.startPlanDay(
            day: day,
            planVersionId: UUID(),
            gymId: gym.id,
            store: store
        )

        vm.updateSet(
            exerciseIndex: 0,
            setIndex: 0,
            weight: 60,
            reps: 6,
            rir: nil,
            confirmCheckOff: true,
            store: store
        )
        #expect(vm.exercises[0].reductionWeight == 57.5)
        #expect(vm.exercises[0].sets[1].weight == 57.5)
    }

    @Test(
        "correcting or unchecking a set with too few reps brings the former weight back",
        arguments: [true, false]
    )
    func rule4ReductionIsUndone(corrects: Bool) throws {
        let (store, gym, press, _, _, _) = try makeFixture()
        let day = TrainingDay(
            name: "Push",
            exercises: [PlanExercise(exerciseId: press.id, sets: 3, repRange: .hypertrophy)]
        )
        let vm = ActiveWorkoutViewModel.startPlanDay(
            day: day,
            planVersionId: UUID(),
            gymId: gym.id,
            store: store
        )
        vm.updateSet(
            exerciseIndex: 0,
            setIndex: 0,
            weight: 60,
            reps: 1,
            rir: nil,
            confirmCheckOff: true,
            store: store
        )
        #expect(vm.exercises[0].sets.dropFirst().map(\.weight) == [57.5, 57.5])

        if corrects {
            vm.updateSet(
                exerciseIndex: 0,
                setIndex: 0,
                weight: 60,
                reps: 10,
                rir: nil,
                confirmCheckOff: false,
                store: store
            )
        } else {
            vm.toggleCheckOff(exerciseIndex: 0, setIndex: 0, store: store)
        }

        #expect(vm.exercises[0].reductionWeight == nil)
        #expect(vm.exercises[0].sets.dropFirst().map(\.weight) == [60, 60])
        #expect(vm.exercises[0].sets.dropFirst().map(\.suggestedWeight) == [60, 60])
    }

    @Test("an own weight is logged as entered after a set with too few reps")
    func ownWeightAfterRule4Reduction() throws {
        let (store, gym, press, _, _, _) = try makeFixture()
        let day = TrainingDay(
            name: "Push",
            exercises: [PlanExercise(exerciseId: press.id, sets: 3, repRange: .hypertrophy)]
        )
        let vm = ActiveWorkoutViewModel.startPlanDay(
            day: day,
            planVersionId: UUID(),
            gymId: gym.id,
            store: store
        )
        vm.updateSet(
            exerciseIndex: 0,
            setIndex: 0,
            weight: 60,
            reps: 1,
            rir: nil,
            confirmCheckOff: true,
            store: store
        )

        vm.updateSet(
            exerciseIndex: 0,
            setIndex: 2,
            weight: 45,
            reps: 10,
            rir: nil,
            confirmCheckOff: false,
            store: store
        )
        vm.updateSet(
            exerciseIndex: 0,
            setIndex: 1,
            weight: 50,
            reps: 10,
            rir: nil,
            confirmCheckOff: true,
            store: store
        )

        #expect(vm.exercises[0].sets.map(\.weight) == [60, 50, 45])
        #expect(vm.exercises[0].sets[1].isCompleted)
    }

    @Test("continuing with another variant keeps the logged sets with their own variant")
    func continueWithVariant() throws {
        let (store, gym, press, _, pressVar, _) = try makeFixture()
        let other = store.saveVariant(
            Variant(exerciseId: press.id, gymAvailability: .allGyms, equipment: "Barbell")
        )
        let day = TrainingDay(
            name: "Push",
            exercises: [PlanExercise(exerciseId: press.id, sets: 3, repRange: .hypertrophy)]
        )
        let vm = ActiveWorkoutViewModel.startPlanDay(
            day: day,
            planVersionId: UUID(),
            gymId: gym.id,
            store: store
        )
        vm.toggleCheckOff(exerciseIndex: 0, setIndex: 0, store: store)

        vm.continueWithVariant(other, forExerciseAt: 0, store: store)
        #expect(vm.selectedExerciseIndex == 1)
        #expect(vm.exercises[1].sets.count == 2)
        vm.updateSet(
            exerciseIndex: 1,
            setIndex: 0,
            weight: 40,
            reps: 10,
            rir: nil,
            confirmCheckOff: true,
            store: store
        )

        let saved = vm.buildSession().exercises
        #expect(saved.map(\.variantId) == [pressVar.id, other.id])
        #expect(saved.map { $0.sets.map(\.weight) } == [[60], [40]])
    }

    @Test("warm-up adds one set per tap and delete supports undo")
    func warmUpAndUndoDelete() throws {
        let (store, gym, press, _, _, _) = try makeFixture()
        let day = TrainingDay(
            name: "Push",
            exercises: [PlanExercise(exerciseId: press.id, sets: 2, repRange: .hypertrophy)]
        )
        let vm = ActiveWorkoutViewModel.startPlanDay(
            day: day,
            planVersionId: UUID(),
            gymId: gym.id,
            store: store
        )

        vm.addWarmUpSet(exerciseIndex: 0, store: store)
        #expect(vm.exercises[0].sets.count == 3)
        #expect(vm.exercises[0].sets[0].type == .warmUp)
        // 60 * 0.6 = 36 -> rounded to 35.0 (step 2.5)
        #expect(vm.exercises[0].sets[0].weight == 35.0)

        vm.deleteSet(exerciseIndex: 0, setIndex: 0, store: store)
        #expect(vm.exercises[0].sets.count == 2)
        vm.restoreDeletedSet(store: store)
        #expect(vm.exercises[0].sets.count == 3)
        #expect(vm.exercises[0].sets[0].type == .warmUp)
    }

    @Test(
        "superset alternates A to B suppressing rest after A and triggering rest after B; split clears pairing"
    )
    func supersetAlternationAndSplit() throws {
        let (store, gym, press, row, _, _) = try makeFixture()
        let day = TrainingDay(
            name: "Upper",
            exercises: [
                PlanExercise(
                    exerciseId: press.id,
                    sets: 2,
                    repRange: .hypertrophy,
                    restSeconds: 120,
                    supersetGroup: 1
                ),
                PlanExercise(
                    exerciseId: row.id,
                    sets: 2,
                    repRange: .hypertrophy,
                    restSeconds: 90,
                    supersetGroup: 1
                ),
            ]
        )
        let vm = ActiveWorkoutViewModel.startPlanDay(
            day: day,
            planVersionId: UUID(),
            gymId: gym.id,
            store: store
        )
        var events: [CompletedSetRestEvent] = []
        vm.onSetRestEvent = { events.append($0) }

        #expect(vm.pillLabel(for: 0) == "1A")
        #expect(vm.pillLabel(for: 1) == "1B")

        vm.toggleCheckOff(exerciseIndex: 0, setIndex: 0, store: store)
        #expect(vm.selectedExerciseIndex == 1)
        #expect(events.last?.suppressRest == true)

        vm.toggleCheckOff(exerciseIndex: 1, setIndex: 0, store: store)
        #expect(vm.selectedExerciseIndex == 0)
        #expect(events.last?.suppressRest == false)

        vm.splitSuperset(exerciseIndex: 0)
        #expect(vm.exercises[0].supersetGroup == nil)
        #expect(vm.exercises[1].supersetGroup == nil)
    }

    @Test("free workout records history without advancing plan cycle")
    func freeWorkoutPreservesCycle() throws {
        let (store, gym, press, _, _, _) = try makeFixture()
        let vm = ActiveWorkoutViewModel.startFreeWorkout(gymId: gym.id, store: store)
        #expect(vm.isFreeWorkout == true)

        vm.addExercise(exerciseId: press.id, store: store)
        vm.toggleCheckOff(exerciseIndex: 0, setIndex: 0, store: store)
        let built = vm.buildSession()
        #expect(built.isFreeWorkout == true)
        #expect(built.exercises[0].sets.count == 1)
    }

    @Test("a workout done with a variant of another gym assigns it to the current gym")
    func savingAssignsUsedVariant() throws {
        let (store, _, press, _, pressVar, _) = try makeFixture()
        let gymB = try #require(store.addGym(name: "Travel Gym"))
        let day = TrainingDay(
            name: "Push",
            exercises: [PlanExercise(exerciseId: press.id, sets: 2, repRange: .hypertrophy)]
        )
        let vm = ActiveWorkoutViewModel.startPlanDay(
            day: day,
            planVersionId: UUID(),
            gymId: gymB.id,
            store: store
        )

        #expect(vm.exercises[0].variantId == nil)
        vm.useVariant(pressVar, forExerciseAt: 0, includesLoggedSets: true, store: store)
        vm.toggleCheckOff(exerciseIndex: 0, setIndex: 0, store: store)

        _ = try #require(vm.saveSession(to: store))

        let refreshed = try #require(store.snapshot.variants.first { $0.id == pressVar.id })
        #expect(refreshed.gymIds.contains(gymB.id))
    }

    /// A workout at "Main" for an exercise that also has a machine at "Travel Gym" and one without a gym.
    private func makeWorkoutWithOtherGyms(
        hasGym: Bool = true
    ) throws -> (GymStore, ActiveWorkoutViewModel, Gym, [Variant]) {
        let (store, gym, press, _, pressVar, _) = try makeFixture()
        let otherGym = try #require(store.addGym(name: "Travel Gym"))
        let others = [
            Variant(exerciseId: press.id, gymAvailability: .allGyms, equipment: "Dumbbell"),
            Variant(
                exerciseId: press.id,
                gymAvailability: .selectedGyms,
                gymIds: [otherGym.id],
                equipment: "Machine",
                weightStep: 2.5
            ),
            Variant(exerciseId: press.id, gymAvailability: .selectedGyms, equipment: "Cable"),
        ].map { store.saveVariant($0) }
        let day = TrainingDay(
            name: "Push",
            exercises: [PlanExercise(exerciseId: press.id, sets: 2, repRange: .hypertrophy)]
        )
        let viewModel = ActiveWorkoutViewModel.startPlanDay(
            day: day,
            planVersionId: UUID(),
            gymId: hasGym ? gym.id : nil,
            store: store
        )
        #expect(viewModel.exercises[0].variantId == pressVar.id)
        return (store, viewModel, gym, others)
    }

    @Test("switching offers the variants of the selected gym and keeps the others apart")
    func switchingSeparatesOtherGyms() throws {
        let (store, vm, _, variants) = try makeWorkoutWithOtherGyms()

        let here = vm.variantsInGym(forExerciseAt: 0, store: store)
        let elsewhere = vm.variantsFromOtherGyms(forExerciseAt: 0, store: store)

        #expect(here.map(\.id) == [variants[0].id])
        #expect(Set(elsewhere.map(\.id)) == Set([variants[1].id, variants[2].id]))
    }

    @Test("without a selected gym all variants are offered together")
    func switchingWithoutGymOffersAll() throws {
        let (store, vm, _, variants) = try makeWorkoutWithOtherGyms(hasGym: false)

        let here = vm.variantsInGym(forExerciseAt: 0, store: store)

        #expect(Set(here.map(\.id)) == Set(variants.map(\.id)))
        #expect(vm.variantsFromOtherGyms(forExerciseAt: 0, store: store).isEmpty)
    }

    @Test(
        "using a variant of another gym leaves its gyms alone and logged sets where they belong",
        arguments: [true, false]
    )
    func usingOtherGymVariant(includesLoggedSets: Bool) throws {
        let (store, vm, _, variants) = try makeWorkoutWithOtherGyms()
        let loggedVariantId = vm.exercises[0].variantId
        vm.toggleCheckOff(exerciseIndex: 0, setIndex: 0, store: store)

        vm.useVariant(
            variants[1],
            forExerciseAt: 0,
            includesLoggedSets: includesLoggedSets,
            store: store
        )

        let used = try #require(store.snapshot.variants.first { $0.id == variants[1].id })
        #expect(used.gymIds == variants[1].gymIds)
        #expect(vm.exercises.last?.variantId == used.id)
        let loggedItem = try #require(vm.exercises.first { $0.sets.contains(where: \.isCompleted) })
        #expect(loggedItem.variantId == (includesLoggedSets ? used.id : loggedVariantId))
    }

    @Test("a variant of another gym that was only tried out is not assigned to the selected gym")
    func savingIgnoresVariantWithoutSets() throws {
        let (store, vm, _, variants) = try makeWorkoutWithOtherGyms()
        let before = try #require(
            store.snapshot.variants.first { $0.id == vm.exercises[0].variantId }
        )
        vm.useVariant(variants[1], forExerciseAt: 0, includesLoggedSets: true, store: store)
        vm.useVariant(before, forExerciseAt: 0, includesLoggedSets: true, store: store)
        vm.toggleCheckOff(exerciseIndex: 0, setIndex: 0, store: store)

        _ = try #require(vm.saveSession(to: store))

        let triedOut = try #require(store.snapshot.variants.first { $0.id == variants[1].id })
        #expect(triedOut.gymIds == variants[1].gymIds)
    }

    @Test("assisted dip with baseWeight progresses net assistance and updates machine setting cue")
    func assistedDipBaseWeightProgression() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let store = GymStore(modelContainer: container, now: { fixedNow })
        let gym = try #require(store.addGym(name: "Main"))
        let dips = store.saveExercise(Exercise(name: "Dips", primaryMuscles: ["Chest", "Triceps"]))
        let dipVar = store.saveVariant(
            Variant(
                exerciseId: dips.id,
                gymAvailability: .selectedGyms,
                gymIds: [gym.id],
                equipment: "Assisted Dip Machine",
                weightKind: .assisted,
                weightStep: 2.5,
                baseWeight: 35
            )
        )
        // Last session hit top of 8-12 range with 25 kg net assistance (60 kg on machine).
        store.saveSession(
            WorkoutSession(
                startedAt: fixedNow.addingTimeInterval(-3 * 86_400),
                exercises: [
                    SessionExercise(
                        variantId: dipVar.id,
                        sets: [
                            WorkoutSet(type: .working, weight: 25, reps: 12),
                            WorkoutSet(type: .working, weight: 25, reps: 12),
                        ]
                    )
                ]
            )
        )

        let day = TrainingDay(
            name: "Push",
            exercises: [PlanExercise(exerciseId: dips.id, sets: 2, repRange: .hypertrophy)]
        )
        let vm = ActiveWorkoutViewModel.startPlanDay(
            day: day,
            planVersionId: UUID(),
            gymId: gym.id,
            store: store
        )

        #expect(vm.exercises[0].sets[0].weight == 22.5)
        let breakdown = try #require(
            dipVar.machineLoadBreakdown(forLoggedWeight: vm.exercises[0].sets[0].weight)
        )
        #expect(
            breakdown
                == Variant.MachineLoadBreakdown(
                    kind: .assistedMachineSetting,
                    value: 57.5,
                    baseWeight: 35
                )
        )
    }

    @Test(
        "refreshVariant preserves logged sets when completed and reloads suggestions when switching before logging"
    )
    func refreshVariantBehavior() throws {
        let (store, gym, press, _, pressVar, _) = try makeFixture()
        let altVar = store.saveVariant(
            Variant(
                exerciseId: press.id,
                gymAvailability: .allGyms,
                equipment: "Barbell",
                weightStep: 5.0
            )
        )
        store.saveSession(
            WorkoutSession(
                // Older than the session with pressVar, so pressVar is preselected.
                startedAt: fixedNow.addingTimeInterval(-4 * 86_400),
                exercises: [
                    SessionExercise(
                        variantId: altVar.id,
                        sets: [
                            WorkoutSet(type: .working, weight: 80, reps: 10),
                            WorkoutSet(type: .working, weight: 80, reps: 10),
                        ]
                    )
                ]
            )
        )
        let day = TrainingDay(
            name: "Push",
            exercises: [PlanExercise(exerciseId: press.id, sets: 2, repRange: .hypertrophy)]
        )
        let vm = ActiveWorkoutViewModel.startPlanDay(
            day: day,
            planVersionId: UUID(),
            gymId: gym.id,
            store: store
        )

        // Before any set is completed, switching variant reloads suggestions from altVar history.
        #expect(vm.exercises[0].variantId == pressVar.id)
        vm.refreshVariant(altVar, forExerciseAt: 0, store: store)
        #expect(vm.exercises[0].variantId == altVar.id)
        #expect(vm.exercises[0].sets[0].weight == 80)

        // After completing a set, switching/editing variant keeps logged sets intact.
        vm.updateSet(
            exerciseIndex: 0,
            setIndex: 0,
            weight: 82.5,
            reps: 9,
            rir: nil,
            confirmCheckOff: true,
            store: store
        )
        vm.refreshVariant(pressVar, forExerciseAt: 0, store: store)
        #expect(vm.exercises[0].variantId == pressVar.id)
        #expect(vm.exercises[0].sets[0].isCompleted == true)
        #expect(vm.exercises[0].sets[0].weight == 82.5)
        #expect(vm.exercises[0].sets[0].reps == 9)
    }

    @Test("nextOpenExerciseIndex skips completed and skipped exercises and wraps around")
    func nextOpenExerciseIndexNavigation() throws {
        let (store, gym, press, row, _, _) = try makeFixture()
        let day = TrainingDay(
            name: "Upper",
            exercises: [
                PlanExercise(exerciseId: press.id, sets: 1, repRange: .hypertrophy),
                PlanExercise(exerciseId: row.id, sets: 1, repRange: .hypertrophy),
            ]
        )
        let vm = ActiveWorkoutViewModel.startPlanDay(
            day: day,
            planVersionId: UUID(),
            gymId: gym.id,
            store: store
        )

        #expect(vm.nextOpenExerciseIndex(after: 0) == 1)
        #expect(vm.nextOpenExerciseIndex(after: 1) == 0)

        vm.toggleSkip(exerciseIndex: 1)
        #expect(vm.nextOpenExerciseIndex(after: 0) == nil)
    }

    @Test("stagnation manual reset updates only unlogged working sets when confirmed")
    func stagnationManualResetAppliesToUnloggedWorkingSets() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let store = GymStore(modelContainer: container, now: { fixedNow })
        let gym = try #require(store.addGym(name: "Main"))
        let press = store.saveExercise(Exercise(name: "Chest Press", primaryMuscles: ["Chest"]))
        let pressVar = store.saveVariant(
            Variant(
                exerciseId: press.id,
                gymAvailability: .selectedGyms,
                gymIds: [gym.id],
                equipment: "Machine",
                weightStep: 2.5
            )
        )
        // Three flat sessions at 60 kg x 10 trigger stagnation flag with 90% reset suggestion (55 kg rounded down to 2.5 step).
        for daysAgo in [9, 6, 3] {
            store.saveSession(
                WorkoutSession(
                    startedAt: fixedNow.addingTimeInterval(-Double(daysAgo) * 86_400),
                    exercises: [
                        SessionExercise(
                            variantId: pressVar.id,
                            sets: [
                                WorkoutSet(type: .working, weight: 60, reps: 10),
                                WorkoutSet(type: .working, weight: 60, reps: 10),
                            ]
                        )
                    ]
                )
            )
        }

        let day = TrainingDay(
            name: "Push",
            exercises: [PlanExercise(exerciseId: press.id, sets: 2, repRange: .hypertrophy)]
        )
        let vm = ActiveWorkoutViewModel.startPlanDay(
            day: day,
            planVersionId: UUID(),
            gymId: gym.id,
            store: store
        )

        let resetWeight = try #require(vm.exercises[0].stagnationResetWeight)
        #expect(resetWeight == 55.0)
        #expect(vm.exercises[0].stagnationHandled == false)

        // Log set 1 at 60 kg, then accept reset: only set 2 should change to 55 kg.
        vm.toggleCheckOff(exerciseIndex: 0, setIndex: 0, store: store)
        vm.applyStagnationReset(exerciseIndex: 0, store: store)
        #expect(vm.exercises[0].stagnationHandled == true)
        #expect(vm.exercises[0].sets[0].weight == 60.0)
        #expect(vm.exercises[0].sets[1].weight == 55.0)
    }

    @Test(
        "Live Activity snapshot tracks current set, blocks check-off without weight, and finishes cleanly"
    )
    func liveActivitySnapshotAndCheckOff() throws {
        let (store, gym, _, row, _, _) = try makeFixture()
        let day = TrainingDay(
            name: "Pull",
            exercises: [PlanExercise(exerciseId: row.id, sets: 2, repRange: .hypertrophy)]
        )
        let vm = ActiveWorkoutViewModel.startPlanDay(
            day: day,
            planVersionId: UUID(),
            gymId: gym.id,
            store: store
        )

        // Missing weight (no history for row yet) should disable direct check-off.
        let initial = vm.currentLiveActivitySnapshot(store: store)
        #expect(initial.exerciseName == "Cable Row")
        #expect(initial.canCheckOff == false)
        #expect(initial.isWorkoutComplete == false)
        #expect(vm.checkOffCurrentSetFromLiveActivity(store: store) == false)

        // Once weight and reps are present, direct check-off succeeds and advances to Set 2.
        vm.updateSet(
            exerciseIndex: 0,
            setIndex: 0,
            weight: 60,
            reps: 10,
            rir: nil,
            confirmCheckOff: false,
            store: store
        )
        let ready = vm.currentLiveActivitySnapshot(store: store)
        #expect(ready.canCheckOff == true)
        #expect(ready.completedSets == 0)
        #expect(ready.totalSets == 2)
        #expect(vm.checkOffCurrentSetFromLiveActivity(store: store) == true)
        #expect(vm.exercises[0].sets[0].isCompleted == true)

        // Check off Set 2 -> workout complete state.
        vm.updateSet(
            exerciseIndex: 0,
            setIndex: 1,
            weight: 60,
            reps: 9,
            rir: nil,
            confirmCheckOff: false,
            store: store
        )
        #expect(vm.checkOffCurrentSetFromLiveActivity(store: store) == true)
        let done = vm.currentLiveActivitySnapshot(store: store)
        #expect(done.isWorkoutComplete == true)
        #expect(done.canCheckOff == false)
        #expect(done.completedSets == 2)
        #expect(done.totalSets == 2)
    }

    // MARK: - Suggestion in the Live Activity

    /// Two sets of the press. With history (60 kg × 10, 10) the suggestion is 60 kg × 11 for the first set.
    private func startPress() throws -> (GymStore, ActiveWorkoutViewModel) {
        let (store, gym, press, _, _, _) = try makeFixture()
        let day = TrainingDay(
            name: "Push",
            exercises: [PlanExercise(exerciseId: press.id, sets: 2, repRange: .hypertrophy)]
        )
        return (
            store,
            ActiveWorkoutViewModel.startPlanDay(
                day: day,
                planVersionId: UUID(),
                gymId: gym.id,
                store: store
            )
        )
    }

    private func enter(
        _ weight: Double?,
        _ reps: Int?,
        inSet index: Int,
        _ vm: ActiveWorkoutViewModel,
        _ store: GymStore
    ) {
        vm.updateSet(
            exerciseIndex: 0,
            setIndex: index,
            weight: weight,
            reps: reps,
            rir: nil,
            confirmCheckOff: false,
            store: store
        )
    }

    @Test("Live Activity offers no suggestion while the set still has the suggested values")
    func noSuggestionForUnchangedValues() throws {
        let (store, vm) = try startPress()

        let snapshot = vm.currentLiveActivitySnapshot(store: store)

        #expect(snapshot.canCheckOff)
        #expect(snapshot.suggestionSummary == nil)
        #expect(vm.useSuggestionFromLiveActivity(store: store) == false)
        #expect(vm.completedSetCount == 0)
    }

    @Test("Live Activity offers the suggestion when weight or reps differ or the weight is missing")
    func suggestionForDifferentValues() throws {
        let (store, vm) = try startPress()
        let suggested = vm.currentLiveActivitySnapshot(store: store).targetSummary
        let row = vm.exercises[0].sets[0]

        let entries: [(Double?, Int?)] = [
            (62.5, row.suggestedReps), (row.suggestedWeight, 7), (nil, row.suggestedReps),
        ]
        for (weight, reps) in entries {
            enter(weight, reps, inSet: 0, vm, store)
            #expect(vm.currentLiveActivitySnapshot(store: store).suggestionSummary == suggested)
        }
    }

    @Test("Using the suggestion logs it and starts the rest, but not after the last set")
    func useSuggestionLogsSetAndControlsRest() throws {
        let (store, vm) = try startPress()
        var suppressed: [Bool] = []
        vm.onSetRestEvent = { suppressed.append($0.suppressRest) }
        let suggested = vm.exercises[0].sets

        for index in 0..<2 {
            enter(70, 9, inSet: index, vm, store)
            #expect(vm.useSuggestionFromLiveActivity(store: store))
        }

        let logged = try #require(vm.buildSession().exercises.first).sets
        #expect(logged.map(\.weight) == suggested.map(\.suggestedWeight))
        #expect(logged.map(\.reps) == suggested.map(\.suggestedReps))
        #expect(suppressed == [false, true])
        #expect(vm.currentLiveActivitySnapshot(store: store).isWorkoutComplete)
        #expect(vm.useSuggestionFromLiveActivity(store: store) == false)
    }

    @Test("A logged warm-up set starts a short rest before the first working set")
    func warmUpStartsShortRest() throws {
        let (store, vm) = try startPress()
        var events: [CompletedSetRestEvent] = []
        vm.onSetRestEvent = { events.append($0) }
        vm.updateTarget(
            exerciseIndex: 0,
            repRange: vm.exercises[0].repRange,
            restSeconds: 180,
            store: store
        )
        vm.addWarmUpSet(exerciseIndex: 0, store: store)

        #expect(vm.checkOffCurrentSetFromLiveActivity(store: store))
        #expect(vm.checkOffCurrentSetFromLiveActivity(store: store))

        #expect(events.map(\.restSeconds) == [60, 180])
        #expect(events.map(\.suppressRest) == [false, false])
    }

    @Test("Live Activity shows the next exercise of the workout, not the one open in the app")
    func liveActivityFollowsWorkoutOrder() throws {
        let (store, vm) = try startPress()
        for name in ["Row", "Curl"] {
            let exercise = store.saveExercise(Exercise(name: name))
            store.saveVariant(
                Variant(exerciseId: exercise.id, gymAvailability: .allGyms, equipment: "Cable")
            )
            vm.addExercise(exerciseId: exercise.id, store: store)
        }
        func shown() -> String { vm.currentLiveActivitySnapshot(store: store).exerciseName }
        let names = vm.exercises.map { item in
            store.snapshot.exercises.first { $0.id == item.exerciseId }?.name
        }

        vm.selectedExerciseIndex = 2
        #expect(shown() == names[0])

        // Another exercise is done first, for example because a machine is taken.
        vm.toggleCheckOff(exerciseIndex: 1, setIndex: 0, store: store)
        vm.selectedExerciseIndex = 0
        #expect(shown() == names[1])

        let draft = vm.makeDraft(restTimerState: .idle)
        let restored = ActiveWorkoutViewModel.restore(from: draft, now: store.now)
        #expect(restored.currentLiveActivitySnapshot(store: store).exerciseName == names[1])

        vm.toggleCheckOff(exerciseIndex: 1, setIndex: 1, store: store)
        vm.toggleCheckOff(exerciseIndex: 1, setIndex: 2, store: store)
        #expect(shown() == names[2])
        vm.toggleSkip(exerciseIndex: 2)
        #expect(shown() == names[0])
    }

    @Test("The rest after the last set of an exercise announces the next exercise")
    func restAnnouncesNextExercise() throws {
        let (store, vm) = try startPress()
        let row = store.saveExercise(Exercise(name: "Cable Row"))
        store.saveVariant(
            Variant(exerciseId: row.id, gymAvailability: .allGyms, equipment: "Cable")
        )
        vm.addExercise(exerciseId: row.id, store: store)
        let press = vm.currentLiveActivitySnapshot(store: store).exerciseName
        var events: [CompletedSetRestEvent] = []
        vm.onSetRestEvent = { events.append($0) }

        vm.toggleCheckOff(exerciseIndex: 0, setIndex: 0, store: store)
        vm.toggleCheckOff(exerciseIndex: 0, setIndex: 1, store: store)

        #expect(events.map(\.exerciseName) == [press, "Cable Row"])
    }

    @Test("A warm-up set in a superset stays on its exercise and starts a short rest")
    func warmUpInSupersetStaysOnExercise() throws {
        let (store, vm) = try startPress()
        let row = try #require(
            store.snapshot.exercises.first { $0.id != vm.exercises[0].exerciseId }
        )
        vm.addExercise(exerciseId: row.id, store: store)
        vm.linkSuperset(indexA: 0, indexB: 1)
        vm.selectedExerciseIndex = 0
        var events: [CompletedSetRestEvent] = []
        vm.onSetRestEvent = { events.append($0) }
        vm.addWarmUpSet(exerciseIndex: 0, store: store)

        vm.toggleCheckOff(exerciseIndex: 0, setIndex: 0, store: store)

        #expect(vm.selectedExerciseIndex == 0)
        #expect(events.map(\.suppressRest) == [false])
    }

    @Test("Live Activity offers the reduced weight when an own weight was entered for the next set")
    func useReducedSuggestion() throws {
        let (store, vm) = try startPress()
        enter(65, 10, inSet: 1, vm, store)
        enter(60, 5, inSet: 0, vm, store)
        vm.toggleCheckOff(exerciseIndex: 0, setIndex: 0, store: store)
        let reduced = try #require(vm.exercises[0].sets[1].suggestedWeight)
        #expect(reduced < 60)

        #expect(vm.useSuggestionFromLiveActivity(store: store))

        #expect(vm.exercises[0].sets[1].weight == reduced)
        #expect(vm.exercises[0].sets[1].isCompleted)
    }

    @Test("Live Activity offers no suggestion without history or for bodyweight exercises")
    func noSuggestionWithoutHistoryOrWeight() throws {
        let (store, gym, _, row, _, _) = try makeFixture()
        let pullUp = store.saveExercise(Exercise(name: "Pull-Up"))
        store.saveVariant(
            Variant(
                exerciseId: pullUp.id,
                gymAvailability: .allGyms,
                equipment: "Bar",
                weightKind: .bodyweight
            )
        )
        for exercise in [row, pullUp] {
            let day = TrainingDay(
                name: "Pull",
                exercises: [PlanExercise(exerciseId: exercise.id, sets: 1, repRange: .hypertrophy)]
            )
            let vm = ActiveWorkoutViewModel.startPlanDay(
                day: day,
                planVersionId: UUID(),
                gymId: gym.id,
                store: store
            )
            enter(exercise.id == row.id ? 50 : nil, 5, inSet: 0, vm, store)

            #expect(vm.currentLiveActivitySnapshot(store: store).canCheckOff)
            #expect(vm.currentLiveActivitySnapshot(store: store).suggestionSummary == nil)
            #expect(vm.useSuggestionFromLiveActivity(store: store) == false)
        }
    }

    @Test("moveExercise reorders forward and backward while keeping selection on the same exercise")
    func moveExercisePreservesSelection() throws {
        let (store, gym, press, row, _, _) = try makeFixture()
        let curl = store.saveExercise(Exercise(name: "Curl", primaryMuscles: ["Biceps"]))
        let day = TrainingDay(
            name: "Upper",
            exercises: [
                PlanExercise(exerciseId: press.id, sets: 1, repRange: .hypertrophy),
                PlanExercise(exerciseId: row.id, sets: 1, repRange: .hypertrophy),
                PlanExercise(exerciseId: curl.id, sets: 1, repRange: .hypertrophy),
            ]
        )
        let vm = ActiveWorkoutViewModel.startPlanDay(
            day: day,
            planVersionId: UUID(),
            gymId: gym.id,
            store: store
        )
        let pressItemId = vm.exercises[0].id

        vm.selectedExerciseIndex = 0
        vm.moveExercise(from: 0, to: 2)
        #expect(vm.exercises.map(\.exerciseId) == [row.id, curl.id, press.id])
        #expect(vm.exercises[vm.selectedExerciseIndex].id == pressItemId)

        vm.moveExercise(from: 2, to: 0)
        #expect(vm.exercises.map(\.exerciseId) == [press.id, row.id, curl.id])
        #expect(vm.exercises[vm.selectedExerciseIndex].id == pressItemId)
    }

    // MARK: - Rest timer events and set labels

    @Test("the last open working set of the workout starts no rest, earlier sets do")
    func finalSetSuppressesRest() throws {
        let (store, gym, press, row, _, _) = try makeFixture()
        let day = TrainingDay(
            name: "Upper",
            exercises: [
                PlanExercise(exerciseId: press.id, sets: 1, repRange: .hypertrophy),
                PlanExercise(exerciseId: row.id, sets: 2, repRange: .hypertrophy),
            ]
        )
        let vm = ActiveWorkoutViewModel.startPlanDay(
            day: day,
            planVersionId: UUID(),
            gymId: gym.id,
            store: store
        )
        var suppressed: [Bool] = []
        vm.onSetRestEvent = { suppressed.append($0.suppressRest) }

        vm.toggleCheckOff(exerciseIndex: 1, setIndex: 0, store: store)
        vm.toggleCheckOff(exerciseIndex: 0, setIndex: 0, store: store)
        vm.toggleCheckOff(exerciseIndex: 1, setIndex: 1, store: store)

        #expect(suppressed == [false, false, true])
    }

    @Test("skipped exercises do not keep the rest timer running after the last set")
    func finalSetIgnoresSkippedExercises() throws {
        let (store, gym, press, row, _, _) = try makeFixture()
        let day = TrainingDay(
            name: "Upper",
            exercises: [
                PlanExercise(exerciseId: press.id, sets: 1, repRange: .hypertrophy),
                PlanExercise(exerciseId: row.id, sets: 2, repRange: .hypertrophy),
            ]
        )
        let vm = ActiveWorkoutViewModel.startPlanDay(
            day: day,
            planVersionId: UUID(),
            gymId: gym.id,
            store: store
        )
        var suppressed: [Bool] = []
        vm.onSetRestEvent = { suppressed.append($0.suppressRest) }
        vm.toggleSkip(exerciseIndex: 1)

        vm.toggleCheckOff(exerciseIndex: 0, setIndex: 0, store: store)

        #expect(suppressed == [true])
    }

    @Test("a plan day starts with the variant last used on that day")
    func planDayPreselectsLastUsedVariant() throws {
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { fixedNow }
        )
        let press = Exercise(name: "Bench Press")
        let barbell = Variant(exerciseId: press.id, gymAvailability: .allGyms, equipment: "Barbell")
        let machine = Variant(exerciseId: press.id, gymAvailability: .allGyms, equipment: "Machine")
        let day = TrainingDay(
            name: "Push",
            exercises: [PlanExercise(exerciseId: press.id, sets: 1, repRange: .hypertrophy)]
        )
        let session = WorkoutSession(
            trainingDayId: day.id,
            startedAt: fixedNow.addingTimeInterval(-86_400),
            exercises: [
                SessionExercise(
                    variantId: machine.id,
                    sets: [WorkoutSet(type: .working, weight: 50, reps: 8)]
                )
            ]
        )
        store.mergeImportedSnapshot(
            GymDataSnapshot(exercises: [press], variants: [barbell, machine], sessions: [session])
        )

        let vm = ActiveWorkoutViewModel.startPlanDay(
            day: day,
            planVersionId: UUID(),
            gymId: nil,
            store: store
        )

        #expect(vm.exercises.first?.variantId == machine.id)
    }

    @Test("a plan day starts with the own rest of an entry or the default of its exercise")
    func planDayResolvesRests() throws {
        let (store, gym, press, row, _, _) = try makeFixture()
        var pressWithRest = press
        pressWithRest.defaultRestSeconds = 150
        store.saveExercise(pressWithRest)
        let entries = [(press.id, nil), (press.id, 60), (row.id, nil)] as [(UUID, Int?)]
        let day = TrainingDay(
            name: "Upper",
            exercises: entries.map {
                PlanExercise(exerciseId: $0, sets: 1, repRange: .hypertrophy, restSeconds: $1)
            }
        )

        let vm = ActiveWorkoutViewModel.startPlanDay(
            day: day,
            planVersionId: UUID(),
            gymId: gym.id,
            store: store
        )

        #expect(vm.exercises.map(\.restSeconds) == [150, 60, 90])
    }

    @Test("a rest changed in the workout applies to its next rests, not to the exercise")
    func restChangeStaysInTheWorkout() throws {
        let (store, gym, press, _, pressVariant, _) = try makeFixture()
        var pressWithRest = press
        pressWithRest.defaultRestSeconds = 150
        store.saveExercise(pressWithRest)
        let vm = ActiveWorkoutViewModel.startFreeWorkout(gymId: gym.id, store: store)
        vm.addExercise(exerciseId: press.id, store: store)
        #expect(vm.exercises[0].restSeconds == 150)
        var rests: [Int] = []
        vm.onSetRestEvent = { rests.append($0.restSeconds) }

        vm.updateRest(exerciseIndex: 0, seconds: 180)
        vm.refreshVariant(pressVariant, forExerciseAt: 0, store: store)
        vm.toggleCheckOff(exerciseIndex: 0, setIndex: 0, store: store)

        #expect(rests == [180])
        #expect(store.snapshot.exercises.first { $0.id == press.id } == pressWithRest)
    }

    @Test(
        "a substitute rests as long as the plan or the user says, otherwise by its own default",
        arguments: [(nil, nil, 45), (60, nil, 60), (nil, 180, 180), (60, 180, 180)]
            as [(Int?, Int?, Int)]
    )
    func substituteResolvesItsRest(plan: Int?, changed: Int?, expected: Int) throws {
        let (store, gym, press, row, _, _) = try makeFixture()
        var rowWithRest = row
        rowWithRest.defaultRestSeconds = 45
        store.saveExercise(rowWithRest)
        let entry = PlanExercise(
            exerciseId: press.id,
            sets: 2,
            repRange: .hypertrophy,
            restSeconds: plan
        )
        let vm = ActiveWorkoutViewModel.startPlanDay(
            day: TrainingDay(name: "Upper", exercises: [entry]),
            planVersionId: UUID(),
            gymId: gym.id,
            store: store
        )
        if let changed { vm.updateRest(exerciseIndex: 0, seconds: changed) }

        vm.substituteExercise(at: 0, with: row.id, store: store)

        #expect(vm.exercises.map(\.exerciseId) == [row.id])
        #expect(vm.exercises.map(\.restSeconds) == [expected])
    }

    @Test("a manual rest uses the rest duration of the current exercise, also after the last set")
    func manualRestUsesCurrentExercise() throws {
        let (store, gym, press, row, _, _) = try makeFixture()
        let day = TrainingDay(
            name: "Upper",
            exercises: [
                PlanExercise(
                    exerciseId: press.id,
                    sets: 1,
                    repRange: .hypertrophy,
                    restSeconds: 120
                ),
                PlanExercise(exerciseId: row.id, sets: 1, repRange: .hypertrophy, restSeconds: 60),
            ]
        )
        let vm = ActiveWorkoutViewModel.startPlanDay(
            day: day,
            planVersionId: UUID(),
            gymId: gym.id,
            store: store
        )
        vm.toggleCheckOff(exerciseIndex: 0, setIndex: 0, store: store)
        vm.toggleCheckOff(exerciseIndex: 1, setIndex: 0, store: store)

        vm.selectedExerciseIndex = 1
        let event = try #require(vm.manualRestEvent(store: store))

        #expect(event.exerciseName == "Cable Row")
        #expect(event.restSeconds == 60)
        #expect(event.suppressRest == false)
    }

    @Test("an empty workout offers no manual rest")
    func manualRestNeedsAnExercise() throws {
        let (store, gym, _, _, _, _) = try makeFixture()
        let vm = ActiveWorkoutViewModel.startFreeWorkout(gymId: gym.id, store: store)

        #expect(vm.manualRestEvent(store: store) == nil)
    }

    @Test("the Live Activity shows the current set with the planned number of working sets")
    func liveActivityShowsPlannedSetCount() throws {
        let (store, gym, press, _, _, _) = try makeFixture()
        let day = TrainingDay(
            name: "Push",
            exercises: [PlanExercise(exerciseId: press.id, sets: 4, repRange: .hypertrophy)]
        )
        let vm = ActiveWorkoutViewModel.startPlanDay(
            day: day,
            planVersionId: UUID(),
            gymId: gym.id,
            store: store
        )
        vm.addWarmUpSet(exerciseIndex: 0, store: store)
        vm.toggleCheckOff(exerciseIndex: 0, setIndex: 0, store: store)
        vm.toggleCheckOff(exerciseIndex: 0, setIndex: 1, store: store)

        let snapshot = vm.currentLiveActivitySnapshot(store: store)

        #expect(snapshot.setLabel.hasSuffix("2/4"))
    }

    @Test(
        "the weight to load is the next open set's, then the last logged one",
        arguments: [([true, false], 62.5), ([true, true], 62.5), ([false, false], 60.0)]
            as [([Bool], Double)]
    )
    func nextDisplayWeight(logged: [Bool], expected: Double) {
        let sets = zip([60.0, 62.5], logged).map {
            ActiveSetRow(type: .working, weight: $0, reps: 10, isCompleted: $1)
        }
        let item = ActiveExerciseItem(
            exerciseId: UUID(),
            variantId: nil,
            repRange: .hypertrophy,
            plannedSets: 2,
            restSeconds: 90,
            sets: sets
        )

        #expect(item.nextDisplayWeight == expected)
    }

    // MARK: - Logged sets are never lost

    private func startPressAndRow(sets: Int = 3) throws -> (GymStore, ActiveWorkoutViewModel) {
        let (store, gym, press, row, _, _) = try makeFixture()
        let day = TrainingDay(
            name: "Upper",
            exercises: [press, row].map {
                PlanExercise(exerciseId: $0.id, sets: sets, repRange: .hypertrophy)
            }
        )
        return (
            store,
            ActiveWorkoutViewModel.startPlanDay(
                day: day,
                planVersionId: UUID(),
                gymId: gym.id,
                store: store
            )
        )
    }

    private func log(_ vm: ActiveWorkoutViewModel, exercise: Int, set: Int, store: GymStore) {
        vm.updateSet(
            exerciseIndex: exercise,
            setIndex: set,
            weight: 60,
            reps: 10,
            rir: nil,
            confirmCheckOff: true,
            store: store
        )
    }

    @Test(
        "no set can be logged before a variant is chosen, with and without a gym",
        arguments: [true, false]
    )
    func loggingNeedsAVariant(hasGym: Bool) throws {
        let (store, gym, _, _, _, _) = try makeFixture()
        let exercise = store.saveExercise(Exercise(name: "Without variant"))
        let vm = ActiveWorkoutViewModel.startFreeWorkout(gymId: hasGym ? gym.id : nil, store: store)
        vm.addExercise(exerciseId: exercise.id, store: store)

        log(vm, exercise: 0, set: 0, store: store)
        vm.toggleCheckOff(exerciseIndex: 0, setIndex: 0, store: store)

        #expect(vm.canCheckOff(exerciseIndex: 0, setIndex: 0) == false)
        #expect(vm.completedSetCount == 0)
        #expect(vm.currentLiveActivitySnapshot(store: store).canCheckOff == false)
    }

    @Test("skipping an exercise keeps its logged sets and moves on to the next open exercise")
    func skippingKeepsLoggedSets() throws {
        let (store, vm) = try startPressAndRow()
        log(vm, exercise: 0, set: 0, store: store)
        log(vm, exercise: 0, set: 1, store: store)

        vm.toggleSkip(exerciseIndex: 0)

        #expect(vm.buildSession().exercises.map(\.sets.count) == [2])
        #expect(vm.completedWorkingSetCount == 2)
        #expect(vm.totalWorkingSetCount == 5)
        #expect(vm.selectedExerciseIndex == 1)
    }

    @Test("skipping another exercise keeps the selection")
    func skippingAnotherExerciseKeepsSelection() throws {
        let (_, vm) = try startPressAndRow()

        vm.toggleSkip(exerciseIndex: 1)

        #expect(vm.selectedExerciseIndex == 0)
    }

    @Test(
        "swapping an exercise with logged sets keeps them and gives the open ones to the new exercise"
    )
    func swappingKeepsLoggedSets() throws {
        let (store, vm) = try startPressAndRow()
        let press = vm.exercises[0].exerciseId
        let row = vm.exercises[1].exerciseId
        log(vm, exercise: 0, set: 0, store: store)

        vm.substituteExercise(at: 0, with: row, store: store)

        #expect(vm.exercises.map(\.exerciseId) == [press, row, row])
        #expect(vm.exercises.map(\.sets.count) == [1, 2, 3])
        #expect(vm.selectedExerciseIndex == 1)
        #expect(vm.buildSession().exercises.map(\.sets.count) == [1])
    }

    @Test("swapping an exercise without logged sets replaces it")
    func swappingReplacesUntouchedExercise() throws {
        let (store, vm) = try startPressAndRow()
        let row = vm.exercises[1].exerciseId

        vm.substituteExercise(at: 0, with: row, store: store)

        #expect(vm.exercises.map(\.exerciseId) == [row, row])
        #expect(vm.exercises.map(\.sets.count) == [3, 3])
        #expect(vm.selectedExerciseIndex == 0)
    }

    // MARK: - Target of the running workout

    @Test("a new target updates open sets and keeps logged and edited ones")
    func newTargetUpdatesOpenSets() throws {
        let (store, vm) = try startPressAndRow()
        log(vm, exercise: 0, set: 0, store: store)
        vm.updateSet(
            exerciseIndex: 0,
            setIndex: 1,
            weight: 65,
            reps: 10,
            rir: nil,
            confirmCheckOff: false,
            store: store
        )

        vm.updateTarget(
            exerciseIndex: 0,
            repRange: RepRange(min: 3, max: 5),
            restSeconds: 180,
            store: store
        )

        // Last time every set had 10 repetitions, so the shorter range asks for more weight.
        // The last session had no third set, so it starts at the lower end of the range.
        #expect(vm.exercises[0].sets.map(\.weight) == [60, 65, 62.5])
        #expect(vm.exercises[0].sets.map(\.reps) == [10, 10, 3])
        #expect(vm.exercises[0].repRange == RepRange(min: 3, max: 5))
        #expect(vm.exercises[0].restSeconds == 180)
    }

    @Test("a rest of 0 seconds starts no timer", arguments: [(0, true), (15, false)])
    func zeroRestStartsNoTimer(restSeconds: Int, isSuppressed: Bool) throws {
        let (store, vm) = try startPressAndRow()
        vm.updateTarget(
            exerciseIndex: 0,
            repRange: .hypertrophy,
            restSeconds: restSeconds,
            store: store
        )
        var suppressed: [Bool] = []
        vm.onSetRestEvent = { suppressed.append($0.suppressRest) }

        log(vm, exercise: 0, set: 0, store: store)

        #expect(suppressed == [isSuppressed])
    }

    @Test("logging a set closes the undo banner")
    func loggingClosesUndo() throws {
        let (store, vm) = try startPressAndRow()
        vm.deleteSet(exerciseIndex: 0, setIndex: 2, store: store)

        log(vm, exercise: 0, set: 0, store: store)

        #expect(vm.undoDeletedSet == nil)
    }

    @Test("removing a set takes the last open working set and undo brings it back")
    func deletesLastOpenWorkingSet() throws {
        let (store, vm) = try startPressAndRow()
        vm.addWarmUpSet(exerciseIndex: 0, store: store)
        for set in [0, 1, 2, 3, 2] {
            vm.toggleCheckOff(exerciseIndex: 0, setIndex: set, store: store)
        }
        let before = vm.exercises[0].sets.map(\.id)

        vm.deleteLastOpenWorkingSet(exerciseIndex: 0, store: store)
        #expect(vm.exercises[0].sets.map(\.id) == [before[0], before[1], before[3]])

        vm.restoreDeletedSet(store: store)
        #expect(vm.exercises[0].sets.map(\.id) == before)
    }

    @Test("a deleted set stays deleted with another variant or exercise", arguments: [0, 1, 2])
    func deletedSetStaysDeleted(change: Int) throws {
        func apply(_ vm: ActiveWorkoutViewModel, _ store: GymStore) {
            let item = vm.exercises[0]
            let other = store.saveVariant(
                Variant(
                    exerciseId: item.exerciseId,
                    gymAvailability: .allGyms,
                    equipment: "Cable",
                    weightStep: 2.5
                )
            )
            switch change {
            case 0: vm.refreshVariant(other, forExerciseAt: 0, store: store)
            case 1: vm.continueWithVariant(other, forExerciseAt: 0, store: store)
            default: vm.substituteExercise(at: 0, with: vm.exercises[1].exerciseId, store: store)
            }
        }

        let (store, vm) = try startPressAndRow()
        vm.deleteLastOpenWorkingSet(exerciseIndex: 0, store: store)
        apply(vm, store)
        #expect(vm.exercises.map(\.sets.count) == [2, 3])

        let (startedStore, started) = try startPressAndRow()
        log(started, exercise: 0, set: 0, store: startedStore)
        started.deleteLastOpenWorkingSet(exerciseIndex: 0, store: startedStore)
        apply(started, startedStore)
        // Switching the variant of all sets keeps one entry, the other changes split it.
        #expect(started.exercises.map(\.sets.count) == (change == 0 ? [2, 3] : [1, 1, 3]))
    }

    @Test("a restored set and a deleted warm-up do not change the number of sets")
    func restoredSetIsKept() throws {
        let (store, vm) = try startPressAndRow()
        vm.deleteLastOpenWorkingSet(exerciseIndex: 0, store: store)
        vm.restoreDeletedSet(store: store)
        vm.addWarmUpSet(exerciseIndex: 0, store: store)
        vm.deleteSet(exerciseIndex: 0, setIndex: 0, store: store)

        vm.substituteExercise(at: 0, with: vm.exercises[1].exerciseId, store: store)

        #expect(vm.exercises[0].sets.count == 3)
    }

    @Test("without an open working set nothing is removed, not even an open warm-up")
    func keepsLoggedSetsAndWarmUps() throws {
        let (store, vm) = try startPressAndRow(sets: 1)
        log(vm, exercise: 0, set: 0, store: store)
        vm.addWarmUpSet(exerciseIndex: 0, store: store)

        vm.deleteLastOpenWorkingSet(exerciseIndex: 0, store: store)

        #expect(vm.exercises[0].sets.map(\.type) == [.warmUp, .working])
        #expect(vm.undoDeletedSet == nil)
    }

    @Test("the reference weight is the suggestion, otherwise the last logged weight")
    func referenceWeight() throws {
        let (store, vm) = try startPressAndRow()

        #expect(vm.referenceWeight(exerciseIndex: 0, setIndex: 0) == 60)
        #expect(vm.referenceWeight(exerciseIndex: 1, setIndex: 0) == nil)

        vm.updateSet(
            exerciseIndex: 1,
            setIndex: 0,
            weight: 40,
            reps: 10,
            rir: nil,
            confirmCheckOff: true,
            store: store
        )
        #expect(vm.referenceWeight(exerciseIndex: 1, setIndex: 1) == 40)
    }

    // MARK: - Weight carried over without history

    private func startRowWorkout(sets: Int) throws -> (GymStore, ActiveWorkoutViewModel) {
        let (store, gym, _, row, _, _) = try makeFixture()
        let day = TrainingDay(
            name: "Pull",
            exercises: [PlanExercise(exerciseId: row.id, sets: sets, repRange: .hypertrophy)]
        )
        return (
            store,
            ActiveWorkoutViewModel.startPlanDay(
                day: day,
                planVersionId: UUID(),
                gymId: gym.id,
                store: store
            )
        )
    }

    @Test("without history the first set is empty and each logged weight pre-fills the open sets")
    func carriesWeightForwardWithoutHistory() throws {
        let (store, vm) = try startRowWorkout(sets: 3)
        #expect(vm.exercises[0].sets.map(\.weight) == [nil, nil, nil])

        vm.updateSet(
            exerciseIndex: 0,
            setIndex: 0,
            weight: 40,
            reps: 10,
            rir: nil,
            confirmCheckOff: true,
            store: store
        )
        #expect(vm.exercises[0].sets.map(\.weight) == [40, 40, 40])

        vm.updateSet(
            exerciseIndex: 0,
            setIndex: 1,
            weight: 45,
            reps: 10,
            rir: nil,
            confirmCheckOff: true,
            store: store
        )
        #expect(vm.exercises[0].sets.map(\.weight) == [40, 45, 45])
    }

    @Test("a weight entered but not logged is not carried over")
    func doesNotCarryUnloggedWeight() throws {
        let (store, vm) = try startRowWorkout(sets: 2)

        vm.updateSet(
            exerciseIndex: 0,
            setIndex: 0,
            weight: 40,
            reps: 10,
            rir: nil,
            confirmCheckOff: false,
            store: store
        )

        #expect(vm.exercises[0].sets.map(\.weight) == [40, nil])
    }

    @Test("a weight the user already entered for a later set is kept")
    func keepsManuallyEnteredLaterWeight() throws {
        let (store, vm) = try startRowWorkout(sets: 3)
        vm.updateSet(
            exerciseIndex: 0,
            setIndex: 2,
            weight: 50,
            reps: 8,
            rir: nil,
            confirmCheckOff: false,
            store: store
        )

        vm.updateSet(
            exerciseIndex: 0,
            setIndex: 0,
            weight: 40,
            reps: 10,
            rir: nil,
            confirmCheckOff: true,
            store: store
        )

        #expect(vm.exercises[0].sets.map(\.weight) == [40, 40, 50])
    }

    @Test(
        "with history the suggested weight stays when an earlier set is logged with another weight"
    )
    func keepsSuggestionWithHistory() throws {
        let (store, gym, press, _, _, _) = try makeFixture()
        let day = TrainingDay(
            name: "Push",
            exercises: [PlanExercise(exerciseId: press.id, sets: 2, repRange: .hypertrophy)]
        )
        let vm = ActiveWorkoutViewModel.startPlanDay(
            day: day,
            planVersionId: UUID(),
            gymId: gym.id,
            store: store
        )

        vm.updateSet(
            exerciseIndex: 0,
            setIndex: 0,
            weight: 65,
            reps: 10,
            rir: nil,
            confirmCheckOff: true,
            store: store
        )

        #expect(vm.exercises[0].sets.map(\.weight) == [65, 60])
    }

    // MARK: - Removing exercises

    /// Press, row and curl with two sets each; `supersetGroups` links them in order.
    private func startThreeExercises(supersetGroups: [Int?] = [nil, nil, nil]) throws -> (
        GymStore, ActiveWorkoutViewModel
    ) {
        let (store, gym, press, row, _, _) = try makeFixture()
        let curl = store.saveExercise(Exercise(name: "Curl", primaryMuscles: ["Biceps"]))
        let day = TrainingDay(
            name: "Upper",
            exercises: zip([press.id, row.id, curl.id], supersetGroups).map { id, group in
                PlanExercise(exerciseId: id, sets: 2, repRange: .hypertrophy, supersetGroup: group)
            }
        )
        return (
            store,
            ActiveWorkoutViewModel.startPlanDay(
                day: day,
                planVersionId: UUID(),
                gymId: gym.id,
                store: store
            )
        )
    }

    @Test(
        "removing an exercise keeps the selection or focuses a remaining neighbor",
        arguments: [
            (selected: 1, removed: 0, expectedOriginalIndex: 1),
            (selected: 1, removed: 2, expectedOriginalIndex: 1),
            (selected: 1, removed: 1, expectedOriginalIndex: 2),
            (selected: 2, removed: 2, expectedOriginalIndex: 1),
        ]
    )
    func removalSelection(selected: Int, removed: Int, expectedOriginalIndex: Int) throws {
        let (_, vm) = try startThreeExercises()
        let ids = vm.exercises.map(\.id)
        vm.selectedExerciseIndex = selected

        vm.removeExercise(at: removed)

        #expect(vm.exercises.count == 2)
        #expect(vm.currentExercise?.id == ids[expectedOriginalIndex])
    }

    @Test("removing the only exercise leaves an empty workout that can be restored")
    func removingLastExercise() throws {
        let (_, vm) = try startRowWorkout(sets: 2)

        vm.removeExercise(at: 0)
        #expect(vm.exercises.isEmpty)
        #expect(vm.currentExercise == nil)

        vm.restoreRemovedExercise()
        #expect(vm.exercises.count == 1)
        #expect(vm.undoRemovedExercise == nil)
    }

    @Test("undo restores a removed exercise with its logged sets at its position")
    func undoRestoresLoggedSets() throws {
        let (store, vm) = try startThreeExercises()
        vm.toggleCheckOff(exerciseIndex: 0, setIndex: 0, store: store)
        let before = vm.exercises

        vm.removeExercise(at: 0)
        #expect(vm.completedWorkingSetCount == 0)
        vm.restoreRemovedExercise()

        #expect(vm.exercises == before)
        #expect(vm.selectedExerciseIndex == 0)
    }

    @Test("removing one of two superset exercises unlinks the other and undo links them again")
    func removalFromPair() throws {
        let (_, vm) = try startThreeExercises(supersetGroups: [1, 1, nil])

        vm.removeExercise(at: 0)
        #expect(vm.exercises.map(\.supersetGroup) == [nil, nil])

        vm.restoreRemovedExercise()
        #expect(vm.exercises.map(\.supersetGroup) == [1, 1, nil])
    }

    @Test("a superset in the middle of a workout continues the numbering")
    func supersetNumbering() throws {
        let (_, vm) = try startThreeExercises(supersetGroups: [nil, 1, 1])

        #expect(vm.exercises.indices.map { vm.pillLabel(for: $0) } == ["1", "2A", "2B"])
    }

    @Test("linking moves the partner next to the exercise and keeps the selection")
    func linkingMovesPartner() throws {
        let (_, vm) = try startThreeExercises()
        let ids = vm.exercises.map(\.id)
        vm.selectedExerciseIndex = 1

        vm.linkSuperset(indexA: 0, indexB: 2)

        #expect(vm.exercises.map(\.id) == [ids[0], ids[2], ids[1]])
        #expect(vm.exercises.map(\.supersetGroup) == [1, 1, nil])
        #expect(vm.currentExercise?.id == ids[1])
    }

    @Test("removing one of three superset exercises keeps the other two linked")
    func removalFromTriple() throws {
        let (_, vm) = try startThreeExercises(supersetGroups: [1, 1, 1])

        vm.removeExercise(at: 1)

        #expect(vm.exercises.map(\.supersetGroup) == [1, 1])
    }

    @Test("undoing a deleted set after reordering restores it in the same exercise")
    func undoSetAfterReorder() throws {
        let (store, vm) = try startThreeExercises()
        let itemId = vm.exercises[0].id
        vm.deleteSet(exerciseIndex: 0, setIndex: 1, store: store)
        vm.moveExercise(from: 0, to: 2)

        vm.restoreDeletedSet(store: store)

        #expect(vm.exercises.first { $0.id == itemId }?.sets.count == 2)
        #expect(vm.exercises.map(\.sets.count) == [2, 2, 2])
    }

    @Test("reordering keeps superset links and the selected exercise")
    func reorderKeepsSuperset() throws {
        let (_, vm) = try startThreeExercises(supersetGroups: [1, 1, nil])
        vm.selectedExerciseIndex = 1
        let selectedId = vm.exercises[1].id

        vm.moveExercise(from: 2, to: 0)

        #expect(vm.exercises.map(\.supersetGroup) == [nil, 1, 1])
        #expect(vm.currentExercise?.id == selectedId)
    }

    @Test("moving a linked exercise away takes only that exercise and dissolves the superset")
    func movingLinkedExercise() throws {
        let (_, vm) = try startThreeExercises(supersetGroups: [1, 1, nil])
        let ids = vm.exercises.map(\.id)

        // As in the list of the overview: the offset before the exercise is taken out.
        vm.moveExercises(from: IndexSet(integer: 0), to: 3)

        #expect(vm.exercises.map(\.id) == [ids[1], ids[2], ids[0]])
        #expect(vm.exercises.map(\.supersetGroup) == [nil, nil, nil])
    }
}

@Suite("ExerciseReorderLayout")
struct ExerciseReorderLayoutTests {
    /// Three pills of width 100 with a gap of 8: centers at 50, 158 and 266.
    private let frames = [0, 108, 216].map { CGRect(x: $0, y: 0, width: 100, height: 44) }

    @Test(
        "the dragged pill takes a slot once its leading edge passes the center of the neighbor",
        arguments: [
            (source: 0, translation: 0.0, target: 0),
            (source: 0, translation: 58.0, target: 0),
            (source: 0, translation: 59.0, target: 1),
            (source: 0, translation: 167.0, target: 2),
            (source: 2, translation: -58.0, target: 2),
            (source: 2, translation: -59.0, target: 1),
            (source: 2, translation: -400.0, target: 0),
        ]
    )
    func targetIndex(source: Int, translation: Double, target: Int) {
        #expect(
            ExerciseReorderLayout.targetIndex(
                source: source,
                translation: translation,
                frames: frames
            ) == target
        )
    }

    @Test("only the pills between source and target move aside")
    func displacement() {
        let right = (0..<4).map {
            ExerciseReorderLayout.displacement(of: $0, source: 0, target: 2, draggedWidth: 100)
        }
        let left = (0..<4).map {
            ExerciseReorderLayout.displacement(of: $0, source: 3, target: 2, draggedWidth: 100)
        }

        #expect(right == [0, -108, -108, 0])
        #expect(left == [0, 0, 108, 0])
    }
}

@Suite("ExerciseStripAutoScroll")
struct ExerciseStripAutoScrollTests {
    /// The zones at the edges of a strip of width 400 end at 56 and begin at 344.
    private func velocity(_ fingerX: Double, reduceMotion: Bool = false) -> CGFloat {
        ExerciseStripAutoScroll.velocity(fingerX: fingerX, width: 400, reduceMotion: reduceMotion)
    }

    @Test("the strip rests while the finger is away from the edges", arguments: [56, 200, 344])
    func restsInTheCenter(fingerX: Double) {
        #expect(velocity(fingerX) == 0)
        #expect(velocity(fingerX, reduceMotion: true) == 0)
    }

    @Test("the strip starts gently and gets faster towards the edge")
    func speedsUpTowardsTheEdge() {
        #expect(velocity(345) > 0)
        #expect(velocity(345) < 41)
        #expect(velocity(372) == 130)
        #expect(velocity(400) == 400)
        #expect(velocity(28) == -130)
        #expect(velocity(0) == -400)
    }

    @Test("a finger beyond the edge does not scroll faster than one at the edge")
    func limitsTheSpeed() {
        #expect(velocity(460) == 400)
        #expect(velocity(-60) == -400)
    }

    @Test("with reduced motion the speed is the same everywhere in the zone")
    func constantWithReducedMotion() {
        #expect(velocity(345, reduceMotion: true) == 120)
        #expect(velocity(400, reduceMotion: true) == 120)
        #expect(velocity(0, reduceMotion: true) == -120)
    }

    @Test("a strip that was not measured yet does not scroll")
    func restsWithoutWidth() {
        #expect(ExerciseStripAutoScroll.velocity(fingerX: 0, width: 0, reduceMotion: false) == 0)
    }

    @Test(
        "scrolling ends at the start and at the end of the strip",
        arguments: [
            (offset: 100.0, velocity: 200.0, maxOffset: 300.0, result: 200.0),
            (offset: 250.0, velocity: 200.0, maxOffset: 300.0, result: 300.0),
            (offset: 300.0, velocity: 200.0, maxOffset: 300.0, result: 300.0),
            (offset: 50.0, velocity: -200.0, maxOffset: 300.0, result: 0.0),
            // All pills fit on the screen.
            (offset: 0.0, velocity: 200.0, maxOffset: -80.0, result: 0.0),
        ]
    )
    func endsAtTheLimits(offset: Double, velocity: Double, maxOffset: Double, result: CGFloat) {
        let scroll = ExerciseStripScroll(offset: offset, maxOffset: maxOffset, width: 400)

        #expect(
            ExerciseStripAutoScroll.offset(after: 0.5, velocity: velocity, in: scroll) == result
        )
    }
}
