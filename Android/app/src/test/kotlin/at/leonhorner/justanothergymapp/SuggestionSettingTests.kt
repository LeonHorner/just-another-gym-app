package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.core.progression.ProgressionRationale
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.training.ActiveWorkoutController
import java.io.File
import java.time.Instant
import java.util.UUID
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir

/** Workouts with the suggestions turned off in the settings. */
class SuggestionSettingTests {
    private val fixedNow = Instant.parse("2026-12-22T10:00:00Z")

    @TempDir lateinit var dir: File
    private lateinit var store: GymStore

    @BeforeEach
    fun makeStore() {
        store = openStore()
    }

    private fun openStore() =
        GymStore(GymLocalStorage(dir), LocalMediaStorage(dir), now = { fixedNow })

    /**
     * Three sets of 8 to 12 repetitions. The last session was 80 kg × 8 and 75 kg × 10, so the
     * suggestion is 80 kg × 9, 75 kg × 11 and 75 kg × 8.
     */
    private fun startWorkout(
        last: List<WorkoutSet> =
            listOf(WorkoutSet(SetType.working, 80.0, 8), WorkoutSet(SetType.working, 75.0, 10)),
        sessions: Int = 1,
    ): ActiveWorkoutController {
        val exercise = store.saveExercise(Exercise(name = "Bench Press"))
        val variant =
            store.saveVariant(
                Variant(
                    exerciseId = exercise.id,
                    gymAvailability = GymAvailability.allGyms,
                    equipment = "Barbell",
                    weightStep = 2.5,
                )
            )
        if (last.isNotEmpty()) {
            repeat(sessions) {
                store.saveSession(
                    WorkoutSession(
                        startedAt = fixedNow.minusSeconds(86_400L * (it + 1)),
                        exercises = listOf(SessionExercise(variantId = variant.id, sets = last)),
                    )
                )
            }
        }
        val exercises = listOf(PlanExercise(exercise.id, sets = 3, repRange = RepRange(8, 12)))
        return ActiveWorkoutController.startPlanDay(
            TrainingDay(name = "Push", exercises = exercises),
            PlanVersion(createdAt = fixedNow).id,
            null,
            store,
        )
    }

    private val ActiveWorkoutController.item
        get() = state.value.exercises.single()

    private val ActiveWorkoutController.values
        get() = item.sets.map { it.weight to it.reps }

    private fun ActiveWorkoutController.enter(set: Int, weight: Double, reps: Int, log: Boolean) =
        updateSet(0, set, weight, reps, rir = null, confirmCheckOff = log, store = store)

    @Test
    fun theSettingIsOnUntilItIsTurnedOffAndIsKept() {
        assertTrue(store.state.value.suggestsWeights)

        store.setSuggestsWeights(false)

        assertFalse(openStore().state.value.suggestsWeights)
    }

    @Test
    fun aHeavierStartIsSuggestedUntilItIsTurnedOffAndTheChoiceIsKept() {
        val controller =
            startWorkout(
                last =
                    listOf(
                        WorkoutSet(SetType.working, 50.0, 12),
                        WorkoutSet(SetType.working, 60.0, 10),
                    )
            )
        assertEquals(listOf(60.0 to 10, 60.0 to 10, 60.0 to 8), controller.values)
        assertEquals(ProgressionRationale.LaterSetWasBetter, controller.item.rationale)

        store.setStartsAtBestSet(false)
        controller.applySuggestionSetting(store)

        assertEquals(listOf(50.0 to 12, 50.0 to 11, 50.0 to 8), controller.values)
        assertFalse(openStore().state.value.progressionOptions.startsAtBestSet)
    }

    @Test
    fun setsStartWithTheValuesOfTheLastSession() {
        store.setSuggestsWeights(false)

        val controller = startWorkout()

        assertEquals(listOf(80.0 to 8, 75.0 to 10, 75.0 to 10), controller.values)
        assertTrue(
            controller.item.sets.all { it.suggestedWeight == null && it.suggestedReps == null }
        )
    }

    @Test
    fun theValuesAndThePreviousSetsComeFromTheSameTrainingDay() {
        store.setSuggestsWeights(false)
        val exercise = store.saveExercise(Exercise(name = "Bench Press"))
        val variant =
            store.saveVariant(
                Variant(exerciseId = exercise.id, equipment = "Barbell", weightStep = 2.5)
            )
        val day =
            TrainingDay(
                name = "Push",
                exercises = listOf(PlanExercise(exercise.id, sets = 2, repRange = RepRange(8, 12))),
            )
        val onDay = WorkoutSet(SetType.working, 70.0, 9)
        val elsewhere = WorkoutSet(SetType.working, 80.0, 11)
        listOf(Triple(day.id, 3L, onDay), Triple(UUID.randomUUID(), 1L, elsewhere)).forEach {
            (dayId, daysAgo, set) ->
            store.saveSession(
                WorkoutSession(
                    planVersionId = UUID.randomUUID(),
                    trainingDayId = dayId,
                    startedAt = fixedNow.minusSeconds(86_400L * daysAgo),
                    exercises = listOf(SessionExercise(variantId = variant.id, sets = listOf(set))),
                )
            )
        }

        val controller = ActiveWorkoutController.startPlanDay(day, UUID.randomUUID(), null, store)
        assertEquals(listOf(onDay), controller.item.previousSets)
        assertEquals(listOf(70.0 to 9, 70.0 to 9), controller.values)

        // Open sets that were not edited are recognized by the values of the same day.
        store.setSuggestsWeights(true)
        controller.applySuggestionSetting(store)
        assertTrue(controller.item.sets.all { it.weight == it.suggestedWeight })
        assertEquals(listOf(onDay), controller.item.previousSets)

        val free = ActiveWorkoutController.startFreeWorkout("Free", null, store)
        free.addExerciseToSession(exercise.id, store)
        assertEquals(listOf(elsewhere), free.item.previousSets)
    }

    @Test
    fun withoutHistoryALoggedWeightIsCarriedForward() {
        store.setSuggestsWeights(false)
        val controller = startWorkout(last = emptyList())
        assertEquals(List(3) { null to 8 }, controller.values)

        controller.enter(0, 60.0, 10, log = true)

        assertEquals(listOf(60.0 to 10, 60.0 to 8, 60.0 to 8), controller.values)
    }

    @Test
    fun loggingOtherValuesLeavesTheOpenSetsAlone() {
        store.setSuggestsWeights(false)
        val controller = startWorkout()
        controller.addWorkingSet(0, store)

        // Fewer repetitions than the target would lower the open sets with suggestions.
        controller.enter(0, 82.5, 5, log = true)

        assertEquals(
            listOf(82.5 to 5, 75.0 to 10, 75.0 to 10, 75.0 to 10),
            controller.values,
        )
    }

    @Test
    fun theNotificationOffersNoSuggestion() {
        store.setSuggestsWeights(false)
        val controller = startWorkout()
        controller.addWarmUpSet(0, store)

        controller.enter(0, 30.0, 5, log = false)
        assertNull(controller.currentNotificationSnapshot(store).suggestionSummary)
        controller.toggleCheckOff(0, 0, store)
        controller.enter(1, 82.5, 9, log = false)

        assertNull(controller.currentNotificationSnapshot(store).suggestionSummary)
        assertFalse(controller.useSuggestionFromNotification(store))
    }

    @Test
    fun noResetIsSuggestedAfterStagnation() {
        val flat = listOf(WorkoutSet(SetType.working, 80.0, 8))
        assertEquals(72.5, startWorkout(flat, sessions = 3).item.resetWeight)

        store.setSuggestsWeights(false)
        val controller = startWorkout(flat, sessions = 3)

        assertFalse(controller.item.isStagnating)
        assertNull(controller.item.resetWeight)
        assertNull(controller.item.resetReps)
    }

    @Test
    fun aRepetitionResetChangesOnlyTheRepetitionsOfOpenWorkingSets() {
        val nearMax = listOf(12, 11, 11).map { WorkoutSet(SetType.working, 80.0, it) }
        val controller = startWorkout(nearMax, sessions = 3)
        assertEquals(listOf(10, 9, 9), controller.item.resetReps)
        assertNull(controller.item.resetWeight)
        controller.addWarmUpSet(0, store)
        val warmUp = controller.values[0]
        controller.toggleCheckOff(0, 0, store)
        controller.enter(1, 80.0, 12, log = true)

        controller.applyManualStagnationReset(0, store)

        assertEquals(listOf(warmUp, 80.0 to 12, 80.0 to 9, 80.0 to 9), controller.values)
        assertFalse(controller.item.isStagnating)
        assertNull(controller.item.resetReps)
    }

    @Test
    fun aReducedWeightComesBackAfterARepetitionReset() {
        val nearMax = listOf(12, 11, 11).map { WorkoutSet(SetType.working, 80.0, it) }
        val controller = startWorkout(nearMax, sessions = 3)
        controller.enter(0, 80.0, 5, log = true)
        controller.applyManualStagnationReset(0, store)
        assertEquals(listOf(80.0 to 5, 77.5 to 9, 77.5 to 9), controller.values)

        controller.enter(0, 80.0, 10, log = true)

        assertEquals(listOf(80.0 to 10, 80.0 to 9, 80.0 to 9), controller.values)
    }

    @Test
    fun turningSuggestionsOffAndOnChangesOnlyOpenSetsThatWereNotEdited() {
        val controller = startWorkout()
        assertEquals(listOf(80.0 to 9, 75.0 to 11, 75.0 to 8), controller.values)
        controller.enter(0, 80.0, 9, log = true)
        controller.enter(2, 70.0, 8, log = false)

        store.setSuggestsWeights(false)
        controller.applySuggestionSetting(store)
        assertEquals(listOf(80.0 to 9, 75.0 to 10, 70.0 to 10), controller.values)

        store.setSuggestsWeights(true)
        controller.applySuggestionSetting(store)
        assertEquals(listOf(80.0 to 9, 75.0 to 11, 70.0 to 8), controller.values)
    }

    @Test
    fun turningSuggestionsOffTakesBackALoweredWeight() {
        val controller = startWorkout(eighty(8, 10))
        controller.enter(0, 80.0, 5, log = true)
        assertEquals(77.5, controller.item.sets[1].weight)

        store.setSuggestsWeights(false)
        controller.applySuggestionSetting(store)

        assertEquals(listOf(80.0 to 5, 80.0 to 10, 80.0 to 10), controller.values)
    }

    private fun eighty(vararg reps: Int) = reps.map { WorkoutSet(SetType.working, 80.0, it) }

    @Test
    fun aReductionLowersOnlySetsThatWereNotPlannedLighter() {
        val controller = startWorkout(eighty(8, 10) + WorkoutSet(SetType.working, 75.0, 9))

        controller.enter(0, 80.0, 5, log = true)

        assertEquals(listOf(80.0 to 5, 77.5 to 11, 75.0 to 10), controller.values)
        assertEquals(ProgressionRationale.InSessionReduction(8), controller.item.rationale)
    }

    @Test
    fun anOwnValueCanBeChangedToTheReducedOne() {
        val controller = startWorkout(eighty(8, 8, 8))
        controller.enter(1, 85.0, 10, log = false)
        controller.enter(0, 80.0, 5, log = true)
        assertEquals(85.0 to 10, controller.values[1])

        controller.enter(1, 77.5, 9, log = false)

        assertEquals(77.5 to 9, controller.values[1])
    }

    @Test
    fun withoutASetToLowerNoReductionIsShown() {
        val controller = startWorkout()

        controller.enter(0, 80.0, 5, log = true)

        assertEquals(listOf(80.0 to 5, 75.0 to 11, 75.0 to 8), controller.values)
        assertEquals(ProgressionRationale.HoldAndAddRep, controller.item.rationale)
    }

    @Test
    fun aSetAddedAfterTooFewRepetitionsGetsTheReducedWeightAndTheLowerEndOfTheRange() {
        val controller = startWorkout(eighty(8, 8, 8))
        controller.enter(0, 80.0, 9, log = true)
        controller.enter(1, 80.0, 9, log = true)
        controller.enter(2, 82.5, 6, log = true)

        controller.addWorkingSet(0, store)
        assertEquals(80.0 to 8, controller.values.last())

        controller.enter(2, 80.0, 6, log = false)
        assertEquals(77.5 to 8, controller.values.last())
    }

    @Test
    fun withoutSuggestionsAnAddedSetRepeatsTheLastOneAlsoBelowTheRange() {
        store.setSuggestsWeights(false)
        val controller = startWorkout(eighty(5, 5, 5))

        controller.addWorkingSet(0, store)

        assertEquals(80.0 to 5, controller.values.last())
    }

    @Test
    fun aWeightResetDoesNotRaiseASetThatWasPlannedLighter() {
        val last = eighty(8) + WorkoutSet(SetType.working, 70.0, 8)
        val controller = startWorkout(last, sessions = 3)

        controller.applyManualStagnationReset(0, store)

        assertEquals(listOf(72.5 to 9, 70.0 to 9, 70.0 to 8), controller.values)
    }

    @Test
    fun anotherTargetKeepsTheValuesOfTheLastSession() {
        store.setSuggestsWeights(false)
        val controller = startWorkout()

        controller.updateTarget(0, RepRange(10, 15), restSeconds = 60, store = store)

        assertEquals(listOf(80.0 to 8, 75.0 to 10, 75.0 to 10), controller.values)
        assertEquals(60, controller.item.restSeconds)
    }
}
