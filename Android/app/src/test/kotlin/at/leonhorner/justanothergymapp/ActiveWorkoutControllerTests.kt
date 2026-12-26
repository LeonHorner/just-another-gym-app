package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.Gym
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.training.ActiveWorkoutController
import at.leonhorner.justanothergymapp.training.CompletedSetRestEvent
import at.leonhorner.justanothergymapp.training.RestTimerState
import java.io.File
import java.time.Instant
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNotNull
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir

class ActiveWorkoutControllerTests {
    private val fixedNow = Instant.parse("2026-12-22T10:00:00Z")

    private fun makeStore(dir: File): GymStore =
        GymStore(
            storage = GymLocalStorage(dir),
            mediaStorage = LocalMediaStorage(dir),
            now = { fixedNow },
        )

    @Test
    fun sequentialCheckOffAndRule4InSessionReduction(@TempDir tempDir: File) {
        val store = makeStore(tempDir)
        val gym = store.addGym("Gym A")!!
        val ex =
            store.saveExercise(Exercise(name = "Bench Press", primaryMuscles = listOf("Chest")))
        val variant =
            store.saveVariant(
                Variant(
                    exerciseId = ex.id,
                    gymAvailability = GymAvailability.selectedGyms,
                    gymIds = listOf(gym.id),
                    equipment = "Barbell",
                    weightKind = WeightKind.absolute,
                    weightStep = 2.5,
                )
            )
        // Prior session at 80 kg x 8, 8, 8 -> suggests 80 kg x 9, 9, 8
        store.saveSession(
            WorkoutSession(
                gymId = gym.id,
                startedAt = fixedNow.minusSeconds(86_400),
                durationSeconds = 1800,
                exercises =
                    listOf(
                        SessionExercise(
                            variantId = variant.id,
                            sets =
                                listOf(
                                    WorkoutSet(SetType.working, 80.0, 8),
                                    WorkoutSet(SetType.working, 80.0, 8),
                                    WorkoutSet(SetType.working, 80.0, 8),
                                ),
                        )
                    ),
            )
        )

        val day =
            TrainingDay(
                name = "Push",
                exercises =
                    listOf(
                        PlanExercise(
                            exerciseId = ex.id,
                            sets = 3,
                            repRange = RepRange(8, 10),
                            restSeconds = 90,
                        )
                    ),
            )
        val controller =
            ActiveWorkoutController.startPlanDay(
                day,
                PlanVersion(createdAt = fixedNow).id,
                gym.id,
                store,
            )

        // Only the first unlogged set can be checked off
        assertTrue(controller.isSetCheckOffEnabled(0, 0))
        assertFalse(controller.isSetCheckOffEnabled(0, 1))
        assertFalse(controller.isSetCheckOffEnabled(0, 2))

        // Out-of-order check-off is ignored
        controller.toggleCheckOff(0, 1, store)
        assertFalse(controller.state.value.exercises[0].sets[1].isCompleted)

        // Completing set 1 below repRange.min triggers Rule 4 reduction on remaining working sets
        val restEvents = mutableListOf<CompletedSetRestEvent>()
        controller.onSetRestEvent = { restEvents.add(it) }
        controller.updateSet(
            0,
            0,
            weight = 80.0,
            reps = 6,
            rir = 0,
            confirmCheckOff = true,
            store = store,
        )

        val setsAfter = controller.state.value.exercises[0].sets
        assertTrue(setsAfter[0].isCompleted)
        assertTrue(controller.isSetCheckOffEnabled(0, 1))
        assertEquals(1, restEvents.size)
        assertFalse(restEvents[0].suppressRest)
        assertTrue((setsAfter[1].suggestedWeight ?: 80.0) < 80.0)
        assertTrue((setsAfter[2].suggestedWeight ?: 80.0) < 80.0)
    }

    @Test
    fun warmUpAddDeleteAndUndoRestore(@TempDir tempDir: File) {
        val store = makeStore(tempDir)
        val ex = store.saveExercise(Exercise(name = "Squat"))
        val variant =
            store.saveVariant(
                Variant(
                    exerciseId = ex.id,
                    gymAvailability = GymAvailability.allGyms,
                    equipment = "Barbell",
                    weightKind = WeightKind.absolute,
                    weightStep = 2.5,
                )
            )
        store.saveSession(
            WorkoutSession(
                startedAt = fixedNow.minusSeconds(86_400),
                durationSeconds = 1800,
                exercises =
                    listOf(
                        SessionExercise(
                            variantId = variant.id,
                            sets = listOf(WorkoutSet(SetType.working, 100.0, 8)),
                        )
                    ),
            )
        )
        val day =
            TrainingDay(
                name = "Legs",
                exercises =
                    listOf(PlanExercise(exerciseId = ex.id, sets = 2, repRange = RepRange(8, 12))),
            )
        val controller =
            ActiveWorkoutController.startPlanDay(
                day,
                PlanVersion(createdAt = fixedNow).id,
                null,
                store,
            )

        controller.addWarmUpSet(0, store)
        assertEquals(3, controller.state.value.exercises[0].sets.size)
        assertEquals(SetType.warmUp, controller.state.value.exercises[0].sets[0].type)

        // Delete warm-up set and restore via undo
        controller.deleteSet(0, 0, store)
        assertEquals(2, controller.state.value.exercises[0].sets.size)
        assertNotNull(controller.state.value.undoDeletedSet)

        controller.restoreDeletedSet(store)
        assertEquals(3, controller.state.value.exercises[0].sets.size)
        assertEquals(SetType.warmUp, controller.state.value.exercises[0].sets[0].type)
        assertNull(controller.state.value.undoDeletedSet)
    }

    @Test
    fun notificationShowsTheNextExerciseOfTheWorkoutAndNotTheOneOpenInTheApp(
        @TempDir tempDir: File
    ) {
        val store = makeStore(tempDir)
        val controller = ActiveWorkoutController.startFreeWorkout("Free", null, store)
        for (name in listOf("Press", "Row", "Curl")) {
            val exercise = store.saveExercise(Exercise(name = name))
            store.saveVariant(
                Variant(
                    exerciseId = exercise.id,
                    gymAvailability = GymAvailability.allGyms,
                    equipment = "Cable",
                )
            )
            controller.addExerciseToSession(exercise.id, store)
        }
        fun shown(from: ActiveWorkoutController = controller) =
            from.currentNotificationSnapshot(store).exerciseName.substringBefore(" ·")

        controller.selectExercise(2)
        assertEquals("Press", shown())

        // Another exercise is done first, for example because a machine is taken.
        controller.toggleCheckOff(1, 0, store)
        controller.selectExercise(0)
        assertEquals("Row", shown())

        val draft = controller.makeDraft(RestTimerState.Idle)
        assertEquals("Row", shown(ActiveWorkoutController.restore(draft) { fixedNow }))

        val announced = mutableListOf<String>()
        controller.onSetRestEvent = { announced += it.exerciseName.substringBefore(" ·") }
        controller.toggleCheckOff(1, 1, store)
        controller.toggleCheckOff(1, 2, store)
        assertEquals("Curl", shown())
        assertEquals(listOf("Row", "Curl"), announced)
        controller.toggleSkipExercise(2)
        assertEquals("Press", shown())
    }

    @Test
    fun loggedWarmUpStartsShortRestAndStaysOnItsSupersetExercise(@TempDir tempDir: File) {
        val store = makeStore(tempDir)
        val exercises =
            listOf("Leg Press", "Leg Curl").map { name ->
                store.saveExercise(Exercise(name = name)).also {
                    store.saveVariant(
                        Variant(
                            exerciseId = it.id,
                            gymAvailability = GymAvailability.allGyms,
                            equipment = "Machine",
                        )
                    )
                }
            }
        val day =
            TrainingDay(
                name = "Legs",
                exercises =
                    exercises.map {
                        PlanExercise(
                            exerciseId = it.id,
                            sets = 2,
                            repRange = RepRange(8, 12),
                            restSeconds = 180,
                        )
                    },
            )
        val controller =
            ActiveWorkoutController.startPlanDay(
                day,
                PlanVersion(createdAt = fixedNow).id,
                null,
                store,
            )
        controller.linkSuperset(0, 1)
        val events = mutableListOf<CompletedSetRestEvent>()
        controller.onSetRestEvent = { events.add(it) }
        repeat(2) { controller.addWarmUpSet(0, store) }

        controller.toggleCheckOff(0, 0, store)
        controller.updateSet(0, 1, 50.0, 8, null, confirmCheckOff = true, store = store)

        assertEquals(
            listOf(60 to false, 60 to false),
            events.map { it.restSeconds to it.suppressRest },
        )
        assertEquals(0, controller.state.value.selectedExerciseIndex)
    }

    @Test
    fun sessionSupersetLinkAlternationSplitAndReorderDoNotMutatePlan(@TempDir tempDir: File) {
        val store = makeStore(tempDir)
        val exA = store.saveExercise(Exercise(name = "Row"))
        val exB = store.saveExercise(Exercise(name = "Press"))
        store.saveVariant(
            Variant(
                exerciseId = exA.id,
                gymAvailability = GymAvailability.allGyms,
                equipment = "Cable",
            )
        )
        store.saveVariant(
            Variant(
                exerciseId = exB.id,
                gymAvailability = GymAvailability.allGyms,
                equipment = "Dumbbell",
            )
        )

        val plannedDay =
            TrainingDay(
                name = "Upper",
                exercises =
                    listOf(
                        PlanExercise(
                            exerciseId = exA.id,
                            sets = 2,
                            repRange = RepRange(8, 12),
                            restSeconds = 90,
                        ),
                        PlanExercise(
                            exerciseId = exB.id,
                            sets = 2,
                            repRange = RepRange(8, 12),
                            restSeconds = 90,
                        ),
                    ),
            )
        val plan =
            store.createPlan(
                "Upper Plan",
                PlanVersion(createdAt = fixedNow, days = listOf(plannedDay)),
            )
        val controller =
            ActiveWorkoutController.startPlanDay(plannedDay, plan.latestVersion!!.id, null, store)

        controller.linkSuperset(0, 1)
        assertEquals("1A", controller.pillLabel(0))
        assertEquals("1B", controller.pillLabel(1))

        val events = mutableListOf<CompletedSetRestEvent>()
        controller.onSetRestEvent = { events.add(it) }

        // Completing A suppresses rest and advances to B
        controller.toggleCheckOff(0, 0, store)
        assertEquals(1, controller.state.value.selectedExerciseIndex)
        assertTrue(events.last().suppressRest)

        // Completing B starts rest and alternates back to A
        controller.toggleCheckOff(1, 0, store)
        assertEquals(0, controller.state.value.selectedExerciseIndex)
        assertFalse(events.last().suppressRest)

        // Split clears superset group from both remaining members
        controller.splitSuperset(0)
        assertNull(controller.state.value.exercises[0].supersetGroup)
        assertNull(controller.state.value.exercises[1].supersetGroup)
        assertEquals("1", controller.pillLabel(0))
        assertEquals("2", controller.pillLabel(1))

        // Move exercise earlier updates selection tracking
        controller.moveExercise(1, 0)
        assertEquals(exB.id, controller.state.value.exercises[0].exerciseId)
        assertEquals(1, controller.state.value.selectedExerciseIndex)

        // Saved plan remains completely untouched
        val savedDay = store.state.value.snapshot.plans.single().latestVersion!!.days.single()
        assertEquals(exA.id, savedDay.exercises[0].exerciseId)
        assertNull(savedDay.exercises[0].supersetGroup)
    }

    @Test
    fun freeWorkoutNeedsAVariantForTheNotificationCheckOff(@TempDir tempDir: File) {
        val store = makeStore(tempDir)
        val gymA = store.addGym("Gym A")!!
        val gymB = store.addGym("Gym B")!!
        val ex = store.saveExercise(Exercise(name = "Pull-Up"))
        val vGymA =
            store.saveVariant(
                Variant(
                    exerciseId = ex.id,
                    gymAvailability = GymAvailability.selectedGyms,
                    gymIds = listOf(gymA.id),
                    equipment = "Bar",
                    weightKind = WeightKind.bodyweight,
                )
            )

        val controller = ActiveWorkoutController.startFreeWorkout("Free", gymB.id, store)
        controller.addExerciseToSession(ex.id, store)
        // No variant matches gymB yet, so notification cannot check off
        assertFalse(controller.currentNotificationSnapshot(store).canCheckOff)
        assertFalse(controller.checkOffCurrentSetFromNotification(store))

        controller.selectVariant(0, vGymA.id, store)

        val snap = controller.currentNotificationSnapshot(store)
        assertTrue(snap.canCheckOff)
        assertTrue(controller.checkOffCurrentSetFromNotification(store))
        assertEquals(1, controller.state.value.completedWorkingSetCount)
        assertEquals(1, controller.buildSession().exercises.single().sets.size)
    }

    /**
     * Saves a workout at a second gym in which the variant of the first gym was chosen, and returns
     * whether that variant is available in the second gym afterwards.
     */
    private fun isAssignedAfterWorkout(
        store: GymStore,
        afterChoosing: (ActiveWorkoutController, own: Variant) -> Unit,
    ): Boolean {
        val home = store.addGym("Home")!!
        val travel = store.addGym("Travel")!!
        val press = store.saveExercise(Exercise(name = "Press"))
        fun variantAt(gym: Gym, equipment: String) =
            store.saveVariant(
                Variant(
                    exerciseId = press.id,
                    gymAvailability = GymAvailability.selectedGyms,
                    gymIds = listOf(gym.id),
                    equipment = equipment,
                    weightKind = WeightKind.bodyweight,
                )
            )
        val other = variantAt(home, "Machine")
        val own = variantAt(travel, "Cable")
        val controller = ActiveWorkoutController.startFreeWorkout("Free", travel.id, store)
        controller.addExerciseToSession(press.id, store)
        controller.selectVariant(0, other.id, store)
        afterChoosing(controller, own)
        controller.toggleCheckOff(0, 0, store)

        controller.saveSession(store)

        return travel.id in store.state.value.snapshot.variants.first { it.id == other.id }.gymIds
    }

    @Test
    fun savingAWorkoutAssignsTheVariantItWasDoneWithToItsGym(@TempDir tempDir: File) {
        assertTrue(isAssignedAfterWorkout(makeStore(tempDir)) { _, _ -> })
    }

    @Test
    fun savingAWorkoutDoesNotAssignAVariantThatWasOnlyTriedOut(@TempDir tempDir: File) {
        val store = makeStore(tempDir)

        val isAssigned =
            isAssignedAfterWorkout(store) { controller, own ->
                controller.selectVariant(0, own.id, store)
            }

        assertFalse(isAssigned)
    }

    // MARK: - Rest timer events and set labels

    /** Bench press with one set and row with two sets, both usable in every gym. */
    private fun startTwoExerciseDay(store: GymStore): ActiveWorkoutController {
        val press = store.saveExercise(Exercise(name = "Bench Press"))
        val row = store.saveExercise(Exercise(name = "Cable Row"))
        store.saveVariant(
            Variant(
                exerciseId = press.id,
                gymAvailability = GymAvailability.allGyms,
                equipment = "Barbell",
            )
        )
        store.saveVariant(
            Variant(
                exerciseId = row.id,
                gymAvailability = GymAvailability.allGyms,
                equipment = "Cable",
            )
        )
        val day =
            TrainingDay(
                name = "Upper",
                exercises =
                    listOf(
                        PlanExercise(
                            exerciseId = press.id,
                            sets = 1,
                            repRange = RepRange(8, 12),
                            restSeconds = 120,
                        ),
                        PlanExercise(
                            exerciseId = row.id,
                            sets = 2,
                            repRange = RepRange(8, 12),
                            restSeconds = 60,
                        ),
                    ),
            )
        return ActiveWorkoutController.startPlanDay(
            day,
            PlanVersion(createdAt = fixedNow).id,
            null,
            store,
        )
    }

    @Test
    fun lastOpenWorkingSetStartsNoRestButEarlierSetsDo(@TempDir tempDir: File) {
        val store = makeStore(tempDir)
        val controller = startTwoExerciseDay(store)
        val suppressed = mutableListOf<Boolean>()
        controller.onSetRestEvent = { suppressed.add(it.suppressRest) }

        controller.toggleCheckOff(1, 0, store)
        controller.toggleCheckOff(0, 0, store)
        controller.toggleCheckOff(1, 1, store)

        assertEquals(listOf(false, false, true), suppressed)
    }

    @Test
    fun skippedExercisesDoNotKeepRestRunningAfterLastSet(@TempDir tempDir: File) {
        val store = makeStore(tempDir)
        val controller = startTwoExerciseDay(store)
        val suppressed = mutableListOf<Boolean>()
        controller.onSetRestEvent = { suppressed.add(it.suppressRest) }
        controller.toggleSkipExercise(1)

        controller.toggleCheckOff(0, 0, store)

        assertEquals(listOf(true), suppressed)
    }

    @Test
    fun manualRestUsesRestDurationOfCurrentExerciseAlsoAfterLastSet(@TempDir tempDir: File) {
        val store = makeStore(tempDir)
        val controller = startTwoExerciseDay(store)
        assertFalse(controller.state.value.hasLoggedSet)
        controller.toggleCheckOff(0, 0, store)
        controller.toggleCheckOff(1, 0, store)
        controller.toggleCheckOff(1, 1, store)
        controller.selectExercise(1)

        val event = controller.manualRestEvent(store)!!

        assertTrue(controller.state.value.hasLoggedSet)
        assertEquals("Cable Row", event.exerciseName)
        assertEquals(60, event.restSeconds)
        assertFalse(event.suppressRest)
    }

    @Test
    fun emptyWorkoutOffersNoManualRest(@TempDir tempDir: File) {
        val store = makeStore(tempDir)
        val controller = ActiveWorkoutController.startFreeWorkout("Free", null, store)

        assertNull(controller.manualRestEvent(store))
    }

    @Test
    fun notificationShowsCurrentSetWithPlannedWorkingSetCount(@TempDir tempDir: File) {
        val store = makeStore(tempDir)
        val controller = startTwoExerciseDay(store)
        controller.selectExercise(1)
        controller.addWarmUpSet(1, store)
        controller.toggleCheckOff(1, 0, store)
        controller.toggleCheckOff(1, 1, store)

        assertTrue(controller.currentNotificationSnapshot(store).setLabel.endsWith("2/2"))
    }

    @Test
    fun setProgressAndWarmUpLabelsAreTranslated() {
        assertEquals("Set 2/3", AppFormatting.setProgressLabel(2, 3, isGerman = false))
        assertEquals("Satz 2/3", AppFormatting.setProgressLabel(2, 3, isGerman = true))
        assertEquals("Warm-up", AppFormatting.warmUpLabel(isGerman = false))
        assertEquals("Aufwärmsatz", AppFormatting.warmUpLabel(isGerman = true))
    }
}
