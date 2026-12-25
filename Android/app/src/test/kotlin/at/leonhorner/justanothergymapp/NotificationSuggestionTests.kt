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
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.training.ActiveWorkoutController
import at.leonhorner.justanothergymapp.training.CompletedSetRestEvent
import at.leonhorner.justanothergymapp.training.WorkoutNotificationAction.CheckOff
import at.leonhorner.justanothergymapp.training.WorkoutNotificationAction.DismissFinished
import at.leonhorner.justanothergymapp.training.WorkoutNotificationAction.Extend15
import at.leonhorner.justanothergymapp.training.WorkoutNotificationAction.Extend30
import at.leonhorner.justanothergymapp.training.WorkoutNotificationAction.SkipRest
import at.leonhorner.justanothergymapp.training.WorkoutNotificationAction.UseSuggestion
import at.leonhorner.justanothergymapp.training.WorkoutNotificationService.Companion.PHASE_READY
import at.leonhorner.justanothergymapp.training.WorkoutNotificationService.Companion.PHASE_RESTING
import at.leonhorner.justanothergymapp.training.WorkoutNotificationService.Companion.PHASE_REST_FINISHED
import at.leonhorner.justanothergymapp.training.WorkoutNotificationService.Companion.PHASE_WORKOUT_COMPLETE
import at.leonhorner.justanothergymapp.training.workoutNotificationActions
import java.io.File
import java.time.Instant
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir

/**
 * Accepting the suggestion from the workout notification when the entered values differ from it.
 */
class NotificationSuggestionTests {
    private val fixedNow = Instant.parse("2026-12-22T10:00:00Z")

    /**
     * Two sets of one exercise. With history (80 kg × 8, 8) the suggestion is 80 kg × 9 for both
     * sets.
     */
    private fun startWorkout(
        dir: File,
        kind: WeightKind = WeightKind.absolute,
        hasHistory: Boolean = true,
    ): Pair<GymStore, ActiveWorkoutController> {
        val store = GymStore(GymLocalStorage(dir), LocalMediaStorage(dir), now = { fixedNow })
        val exercise = store.saveExercise(Exercise(name = "Bench Press"))
        val variant =
            store.saveVariant(
                Variant(
                    exerciseId = exercise.id,
                    gymAvailability = GymAvailability.allGyms,
                    equipment = "Barbell",
                    weightKind = kind,
                    weightStep = 2.5,
                )
            )
        if (hasHistory) {
            val weight = if (kind == WeightKind.bodyweight) null else 80.0
            val set = WorkoutSet(type = SetType.working, weight = weight, reps = 8)
            store.saveSession(
                WorkoutSession(
                    startedAt = fixedNow.minusSeconds(86_400),
                    exercises =
                        listOf(SessionExercise(variantId = variant.id, sets = listOf(set, set))),
                )
            )
        }
        val day =
            TrainingDay(
                name = "Push",
                exercises =
                    listOf(
                        PlanExercise(
                            exerciseId = exercise.id,
                            sets = 2,
                            repRange = RepRange(8, 12),
                            restSeconds = 90,
                        )
                    ),
            )
        return store to
            ActiveWorkoutController.startPlanDay(
                day,
                PlanVersion(createdAt = fixedNow).id,
                null,
                store,
            )
    }

    private fun ActiveWorkoutController.enter(
        setIndex: Int,
        weight: Double?,
        reps: Int?,
        store: GymStore,
    ) =
        updateSet(
            0,
            setIndex,
            weight = weight,
            reps = reps,
            rir = null,
            confirmCheckOff = false,
            store = store,
        )

    @Test
    fun noSuggestionIsOfferedWhileTheSetStillHasTheSuggestedValues(@TempDir dir: File) {
        val (store, controller) = startWorkout(dir)

        assertTrue(controller.currentNotificationSnapshot(store).canCheckOff)
        assertNull(controller.currentNotificationSnapshot(store).suggestionSummary)
        assertFalse(controller.useSuggestionFromNotification(store))
        assertEquals(0, controller.state.value.completedWorkingSetCount)
    }

    @Test
    fun aDifferentWeightOrDifferentRepsOfferTheSuggestion(@TempDir dir: File) {
        val (store, controller) = startWorkout(dir)

        controller.enter(0, weight = 82.5, reps = 9, store = store)
        assertEquals("80 kg × 9", controller.currentNotificationSnapshot(store).suggestionSummary)

        controller.enter(0, weight = 80.0, reps = 7, store = store)
        assertEquals("80 kg × 9", controller.currentNotificationSnapshot(store).suggestionSummary)
    }

    @Test
    fun usingTheSuggestionLogsItAndStartsTheRest(@TempDir dir: File) {
        val (store, controller) = startWorkout(dir)
        val rests = mutableListOf<CompletedSetRestEvent>()
        controller.onWorkingSetRestEvent = rests::add
        controller.enter(0, weight = 82.5, reps = 6, store = store)

        assertTrue(controller.useSuggestionFromNotification(store))

        val logged = controller.buildSession().exercises.single().sets.single()
        assertEquals(80.0, logged.weight)
        assertEquals(9, logged.reps)
        assertFalse(rests.single().suppressRest)
        assertNull(controller.currentNotificationSnapshot(store).suggestionSummary)
    }

    @Test
    fun usingTheSuggestionForTheLastSetStartsNoRest(@TempDir dir: File) {
        val (store, controller) = startWorkout(dir)
        val rests = mutableListOf<CompletedSetRestEvent>()
        controller.toggleCheckOff(0, 0, store)
        controller.onWorkingSetRestEvent = rests::add
        controller.enter(1, weight = 70.0, reps = 9, store = store)

        assertTrue(controller.useSuggestionFromNotification(store))

        assertTrue(rests.single().suppressRest)
        assertTrue(controller.currentNotificationSnapshot(store).isWorkoutComplete)
        assertNull(controller.currentNotificationSnapshot(store).suggestionSummary)
        assertFalse(controller.useSuggestionFromNotification(store))
    }

    @Test
    fun theReducedWeightIsOfferedWhenAnOwnWeightWasEnteredForTheNextSet(@TempDir dir: File) {
        val (store, controller) = startWorkout(dir)
        controller.enter(1, weight = 85.0, reps = 9, store = store)
        controller.enter(0, weight = 80.0, reps = 5, store = store)

        controller.toggleCheckOff(0, 0, store)

        val reduced = controller.state.value.exercises.single().sets[1].suggestedWeight!!
        assertTrue(reduced < 80.0)
        assertTrue(controller.useSuggestionFromNotification(store))
        assertEquals(reduced, controller.buildSession().exercises.single().sets[1].weight)
    }

    @Test
    fun withoutHistoryNoSuggestionIsOffered(@TempDir dir: File) {
        val (store, controller) = startWorkout(dir, hasHistory = false)
        controller.enter(0, weight = 60.0, reps = 10, store = store)

        assertNull(controller.currentNotificationSnapshot(store).suggestionSummary)
        assertFalse(controller.useSuggestionFromNotification(store))
    }

    @Test
    fun bodyweightExercisesKeepOnlyTheCheckOff(@TempDir dir: File) {
        val (store, controller) = startWorkout(dir, kind = WeightKind.bodyweight)
        controller.enter(0, weight = null, reps = 5, store = store)

        assertNull(controller.currentNotificationSnapshot(store).suggestionSummary)
        assertFalse(controller.useSuggestionFromNotification(store))
    }

    @Test
    fun theSuggestionTakesThePlaceOfASecondaryRestAction() {
        assertEquals(
            listOf(Extend15, UseSuggestion, CheckOff),
            workoutNotificationActions(PHASE_RESTING, true, true),
        )
        assertEquals(
            listOf(Extend15, UseSuggestion, CheckOff),
            workoutNotificationActions(PHASE_REST_FINISHED, true, true),
        )
        assertEquals(
            listOf(UseSuggestion, CheckOff),
            workoutNotificationActions(PHASE_READY, true, true),
        )
    }

    @Test
    fun withoutASuggestionTheActionsStayAsTheyWere() {
        assertEquals(
            listOf(Extend15, SkipRest, CheckOff),
            workoutNotificationActions(PHASE_RESTING, true, false),
        )
        assertEquals(
            listOf(Extend15, Extend30, SkipRest),
            workoutNotificationActions(PHASE_RESTING, false, false),
        )
        assertEquals(
            listOf(Extend15, Extend30, CheckOff),
            workoutNotificationActions(PHASE_REST_FINISHED, true, false),
        )
        assertEquals(
            listOf(Extend15, Extend30, DismissFinished),
            workoutNotificationActions(PHASE_REST_FINISHED, false, false),
        )
        assertEquals(listOf(CheckOff), workoutNotificationActions(PHASE_READY, true, false))
        assertTrue(workoutNotificationActions(PHASE_READY, false, false).isEmpty())
        assertTrue(workoutNotificationActions(PHASE_WORKOUT_COMPLETE, false, false).isEmpty())
    }
}
