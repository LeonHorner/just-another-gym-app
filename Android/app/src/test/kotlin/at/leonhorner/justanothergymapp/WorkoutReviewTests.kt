package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.core.statistics.WorkoutImprovement
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.training.CompletedWorkout
import at.leonhorner.justanothergymapp.training.SessionEditing
import at.leonhorner.justanothergymapp.training.trainingDayName
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir
import java.io.File
import java.time.Instant
import java.util.Locale
import java.util.UUID

/** Finished and past workouts. */
class WorkoutReviewTests {
    private val fixedNow = Instant.parse("2026-12-22T10:00:00Z")

    private fun makeStore(dir: File) = GymStore(GymLocalStorage(dir), LocalMediaStorage(dir), now = { fixedNow })

    private fun makeSession(
        weight: Double = 60.0,
        startedAt: Instant = fixedNow,
        variantId: UUID = UUID.randomUUID(),
    ) = WorkoutSession(
        startedAt = startedAt,
        durationSeconds = 3600,
        exercises = listOf(
            SessionExercise(variantId, note = "Seat 4", sets = listOf(WorkoutSet(SetType.working, weight, 8))),
        ),
    )

    private fun SessionEditing.withWeight(weight: Double) = update { session ->
        session.copy(exercises = session.exercises.map { it.copy(sets = listOf(WorkoutSet(SetType.working, weight, 8))) })
    }

    @Test
    fun pastWorkoutCannotBeChangedUntilEditingStarts() {
        val session = makeSession()

        val editing = SessionEditing(session).withWeight(100.0)

        assertFalse(editing.isEditing)
        assertFalse(editing.hasChanges)
        assertEquals(session, editing.session)
    }

    @Test
    fun savingKeepsTheChangesAndReturnsToViewMode() {
        val changed = SessionEditing(makeSession()).begin().withWeight(62.5)
        assertTrue(changed.hasChanges)

        val saved = changed.commit()

        assertFalse(saved.isEditing)
        assertFalse(saved.hasChanges)
        assertEquals(62.5, saved.session.exercises[0].sets[0].weight)
    }

    @Test
    fun cancellingRestoresTheLastSavedState() {
        val saved = SessionEditing(makeSession()).begin().withWeight(62.5).commit()

        val cancelled = saved.begin().withWeight(1.0).cancel()

        assertFalse(cancelled.isEditing)
        assertEquals(saved.session, cancelled.session)
    }

    @Test
    fun editingWithoutChangesHasNothingToSave() {
        assertFalse(SessionEditing(makeSession()).begin().hasChanges)
    }

    @Test
    fun completedWorkoutIsComparedWithTheStoredHistory(@TempDir dir: File) {
        val store = makeStore(dir)
        val exercise = store.saveExercise(Exercise(name = "Squat"))
        val variant = store.saveVariant(
            Variant(exerciseId = exercise.id, gymAvailability = GymAvailability.allGyms, equipment = "Barbell"),
        )
        store.saveSession(makeSession(startedAt = fixedNow.minusSeconds(86_400), variantId = variant.id))
        val session = makeSession(weight = 62.5, variantId = variant.id)
        store.saveSession(session)

        val summary = CompletedWorkout.from(session, "Legs", store.state.value.snapshot).summary

        assertEquals(500.0, summary.tonnage)
        assertEquals(1, summary.improvedExerciseCount)
        assertEquals(WorkoutImprovement.MoreWeight(from = 60.0, to = 62.5), summary.exercises.first().improvements.first())
    }

    @Test
    fun workoutIsNamedAfterItsPlanDayAlsoWhenANewerPlanVersionExists(@TempDir dir: File) {
        val store = makeStore(dir)
        val day = TrainingDay(name = "Upper A")
        val version = PlanVersion(createdAt = fixedNow, days = listOf(day))
        val plan = store.createPlan("Plan", version)
        store.appendPlanVersion(PlanVersion(createdAt = fixedNow.plusSeconds(60), days = listOf(TrainingDay(name = "New"))), plan.id)
        val snapshot = store.state.value.snapshot
        val session = makeSession().copy(planVersionId = version.id, trainingDayId = day.id)

        assertEquals("Upper A", snapshot.trainingDayName(session))
        assertNull(snapshot.trainingDayName(session.copy(trainingDayId = UUID.randomUUID())))
        assertNull(snapshot.trainingDayName(makeSession()))
    }

    @Test
    fun loggedSetsAreDescribedWithLoadRepetitionsDistanceAndTime() {
        fun text(set: WorkoutSet, kind: WeightKind = WeightKind.absolute) =
            AppFormatting.formatLoggedSet(set, kind, WeightUnit.kg, Locale.US)

        assertEquals("60 kg × 8", text(WorkoutSet(SetType.working, 60.0, 8)))
        assertEquals("−20 kg × 8", text(WorkoutSet(SetType.working, 20.0, 8), WeightKind.assisted))
        assertEquals("400 m · 2:05", text(WorkoutSet(SetType.working, distanceMeters = 400.0, durationSeconds = 125)))
    }

    @Test
    fun improvementsAreDescribedInBothLanguages() {
        fun text(improvement: WorkoutImprovement, isGerman: Boolean, kind: WeightKind = WeightKind.absolute) =
            AppFormatting.improvementText(improvement, kind, WeightUnit.kg, isGerman, Locale.US)

        assertEquals("2.5 kg more than last time", text(WorkoutImprovement.MoreWeight(60.0, 62.5), false))
        assertEquals("5 kg weniger Unterstützung als beim letzten Mal", text(WorkoutImprovement.MoreWeight(25.0, 20.0), true, WeightKind.assisted))
        assertEquals("1 more rep than last time", text(WorkoutImprovement.MoreReps(1), false))
        assertEquals("3 Wiederholungen mehr als beim letzten Mal", text(WorkoutImprovement.MoreReps(3), true))
        assertEquals("Neues Bestgewicht: 62.5 kg", text(WorkoutImprovement.RecordWeight(62.5), true))
    }
}
