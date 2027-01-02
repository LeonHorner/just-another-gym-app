package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.core.export.BackupCodec
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.PlanCycle
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.PlannedWorkout
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.data.PlannedWorkoutDraft
import at.leonhorner.justanothergymapp.training.ActiveWorkoutController
import at.leonhorner.justanothergymapp.training.RestTimerState
import at.leonhorner.justanothergymapp.ui.planned.formatPlannedDay
import java.io.File
import java.time.Instant
import java.time.LocalDate
import java.util.Locale
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir

/** Single workouts that are planned in advance, from storing them to the finished session. */
class PlannedWorkoutTests {
    private val now = Instant.parse("2026-12-22T10:00:00Z")
    private val day = LocalDate.of(2026, 12, 24)

    private fun makeStore(dir: File) =
        GymStore(GymLocalStorage(dir), LocalMediaStorage(dir), now = { this.now })

    private val GymStore.planned
        get() = state.value.snapshot.plannedWorkouts

    private fun GymStore.planWorkout(): PlannedWorkout {
        val exercise = saveExercise(Exercise(name = "Push-Up"))
        val workout =
            PlannedWorkout(
                name = "Hotel",
                day = day,
                exercises = listOf(PlanExercise(exercise.id, 2, RepRange(8, 12), 60)),
                createdAt = now(),
            )
        savePlannedWorkout(workout)
        return workout
    }

    @Test
    fun aPlannedWorkoutIsStoredRescheduledAndDeletedWithoutAPlan(@TempDir dir: File) {
        val store = makeStore(dir)
        val workout = store.planWorkout()
        assertFalse(store.state.value.isEmptyFirstLaunch)

        store.savePlannedWorkout(workout.copy(day = null))
        assertEquals(listOf(workout.copy(day = null)), store.planned)
        assertEquals(store.planned, makeStore(dir).planned)

        store.deletePlannedWorkout(workout.id)
        assertTrue(store.planned.isEmpty())
    }

    @Test
    fun deletingAGymClearsItInPlannedWorkouts(@TempDir dir: File) {
        val store = makeStore(dir)
        val gym = store.addGym("Hotel gym")!!
        val workout = store.planWorkout()
        store.savePlannedWorkout(workout.copy(gymId = gym.id))

        store.deleteGym(gym.id)

        assertEquals(listOf(workout), store.planned)
    }

    @Test
    fun aBackupAddsNewPlannedWorkoutsAndKeepsStoredOnes(@TempDir dir: File) {
        val store = makeStore(dir)
        val stored = store.planWorkout()
        val added = PlannedWorkout(name = "Park", createdAt = now)
        val backup =
            store.state.value.snapshot.copy(
                plannedWorkouts = listOf(stored.copy(name = "Other name"), added)
            )

        store.mergeImportedSnapshot(BackupCodec.decode(BackupCodec.export(backup, now)).snapshot)

        assertEquals(listOf(stored, added), store.planned)
    }

    @Test
    fun aPlannedWorkoutCompletesItselfAndLeavesThePlanCycleUnchanged(@TempDir dir: File) {
        val store = makeStore(dir)
        val plan =
            store.createPlan(
                "Summer",
                PlanVersion(createdAt = now, days = listOf(TrainingDay(name = "Push"))),
            )
        val workout = store.planWorkout()
        val cycle = PlanCycle.status(plan, store.state.value.snapshot.sessions)

        val controller = ActiveWorkoutController.startPlannedWorkout(workout, null, store)
        controller.updateSet(0, 0, 20.0, 10, null, store = store, confirmCheckOff = true)
        // The app may be closed during the workout.
        val restored =
            ActiveWorkoutController.restore(controller.makeDraft(RestTimerState.Idle)) { now }
        restored.applyLanguageChange("Freies Training")
        assertEquals("Hotel", restored.state.value.title)
        val session = restored.saveSession(store)!!

        assertEquals("Hotel", session.name)
        assertNull(session.trainingDayId)
        assertNull(session.planVersionId)
        assertEquals(listOf(workout.completedWith(session)), store.planned)
        assertTrue(store.planned.single().isCompleted)
        assertEquals(cycle, PlanCycle.status(plan, listOf(session)))

        store.deletePlannedWorkout(workout.id)
        assertEquals(listOf(session), store.state.value.snapshot.sessions)
    }

    @Test
    fun aPlannedWorkoutDeletedDuringItsSessionDoesNotComeBack(@TempDir dir: File) {
        val store = makeStore(dir)
        val workout = store.planWorkout()
        val controller = ActiveWorkoutController.startPlannedWorkout(workout, null, store)
        controller.updateSet(0, 0, 20.0, 10, null, store = store, confirmCheckOff = true)

        store.deletePlannedWorkout(workout.id)
        controller.saveSession(store)

        assertTrue(store.planned.isEmpty())
        assertEquals("Hotel", store.state.value.snapshot.sessions.single().name)
    }

    @Test
    fun theDraftNeedsANameAndLeavesOutEmptyTexts() {
        val exercise = Exercise(name = "Push-Up")
        val draft = PlannedWorkoutDraft(PlannedWorkout(name = "", createdAt = now))
        assertFalse(draft.copy(name = " ").isValid)

        val named =
            draft.copy(
                name = " Hotel ",
                day = day,
                note = " ",
                plan = draft.plan.addExercise(0, exercise.id),
            )
        assertTrue(named.isValid)
        val workout = named.toWorkout()
        assertEquals("Hotel", workout.name)
        assertEquals(day, workout.day)
        assertNull(workout.note)
        assertEquals(listOf(exercise.id), workout.exercises.map { it.exerciseId })
        assertEquals(PlannedWorkoutDraft(workout).toWorkout(), workout)

        val withoutReps =
            named.plan.updateDay(0) { day ->
                day.copy(exercises = day.exercises.map { it.copy(repMinText = "") })
            }
        assertFalse(named.copy(plan = withoutReps).isValid)
    }

    @Test
    fun daysCanBeChosenFromTodayOnAndAPassedOneStaysPossible() {
        val twoYearsLater = LocalDate.of(2028, 12, 24)

        assertEquals(day..twoYearsLater, PlannedWorkoutDraft.selectableDays(day, null))
        assertEquals(
            day.minusDays(3)..twoYearsLater,
            PlannedWorkoutDraft.selectableDays(day, day.minusDays(3)),
        )
    }

    @Test
    fun theYearOfAPlannedDayIsOnlyShownWhenItIsAnotherOne() {
        val nextYear = LocalDate.of(2027, 1, 5)

        assertEquals("Thu, Dec 24", formatPlannedDay(day, day, Locale.US))
        assertEquals("Tue, Jan 5, 2027", formatPlannedDay(nextYear, day, Locale.US))
        assertEquals("Di., 5. Jan. 2027", formatPlannedDay(nextYear, day, Locale.GERMANY))
    }
}
