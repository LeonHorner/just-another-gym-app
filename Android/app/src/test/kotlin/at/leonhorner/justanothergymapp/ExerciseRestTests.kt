package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.data.PlanDraft
import at.leonhorner.justanothergymapp.training.ActiveWorkoutController
import java.io.File
import java.time.Instant
import java.util.UUID
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir
import org.junit.jupiter.params.ParameterizedTest
import org.junit.jupiter.params.provider.CsvSource

/** Where the rest of an exercise in a running workout comes from. */
class ExerciseRestTests {
    private val fixedNow = Instant.parse("2026-12-22T10:00:00Z")

    @TempDir lateinit var tempDir: File
    private lateinit var store: GymStore

    @BeforeEach
    fun createStore() {
        store = openStore()
    }

    private fun openStore() =
        GymStore(GymLocalStorage(tempDir), LocalMediaStorage(tempDir), now = { fixedNow })

    private fun exercise(name: String, defaultRest: Int?): Exercise {
        val exercise = store.saveExercise(Exercise(name = name, defaultRestSeconds = defaultRest))
        store.saveVariant(
            Variant(
                exerciseId = exercise.id,
                gymAvailability = GymAvailability.allGyms,
                equipment = "Barbell",
            )
        )
        return exercise
    }

    private fun startPlanDay(vararg entries: Pair<Exercise, Int?>) =
        ActiveWorkoutController.startPlanDay(
            day =
                TrainingDay(
                    name = "Push",
                    exercises =
                        entries.map { (exercise, rest) ->
                            PlanExercise(exercise.id, 2, RepRange.HYPERTROPHY, rest)
                        },
                ),
            planVersionId = UUID.randomUUID(),
            gymId = null,
            store = store,
        )

    private val ActiveWorkoutController.rests
        get() = state.value.exercises.map { it.restSeconds }

    @Test
    fun aPlanDayStartsWithTheOwnRestOfAnEntryOrTheDefaultOfItsExercise() {
        val press = exercise("Press", defaultRest = 150)
        val row = exercise("Row", defaultRest = null)

        val workout = startPlanDay(press to null, press to 60, row to null)

        assertEquals(listOf(150, 60, 90), workout.rests)
    }

    @Test
    fun aRestChangedInTheWorkoutAppliesToItsNextRestsAndNotToTheExercise() {
        val press = exercise("Press", defaultRest = 150)
        val workout = startPlanDay()
        workout.addExerciseToSession(press.id, store)
        assertEquals(listOf(150), workout.rests)
        val started = mutableListOf<Int>()
        workout.onSetRestEvent = { started += it.restSeconds }

        workout.updateRest(0, 180)
        workout.toggleCheckOff(0, 0, store)

        assertEquals(listOf(180), started)
        assertEquals(listOf(press), store.state.value.snapshot.exercises)
    }

    @ParameterizedTest
    @CsvSource(",,45", "60,,60", ",180,180", "60,180,180")
    fun aSubstituteRestsAsLongAsThePlanOrTheUserSaysOtherwiseByItsOwnDefault(
        plan: Int?,
        changed: Int?,
        expected: Int,
    ) {
        val press = exercise("Press", defaultRest = 150)
        val row = exercise("Row", defaultRest = 45)
        val workout = startPlanDay(press to plan)
        changed?.let { workout.updateRest(0, it) }

        workout.substituteExercise(0, row.id, store)

        assertEquals(listOf(row.id), workout.state.value.exercises.map { it.exerciseId })
        assertEquals(listOf(expected), workout.rests)
    }

    @Test
    fun aNewPlanEntryFollowsItsExerciseAndAnOwnRestIsKept() {
        val added = PlanDraft.Exercise(exerciseId = UUID.randomUUID())
        val day =
            PlanDraft.Day(name = "Push", exercises = listOf(added, added.copy(restSeconds = 60)))
        val version =
            PlanDraft(name = "Plan", days = listOf(day)).toVersion(fixedNow, "New") { "Day" }
        assertEquals(listOf(null, 60), version.days[0].exercises.map { it.restSeconds })

        val reopened = PlanDraft.of(Plan(name = "Plan", versions = listOf(version)), "Day 1")
        assertEquals(listOf(null, 60), reopened.days[0].exercises.map { it.restSeconds })
    }

    @Test
    fun theDefaultRestIsStoredAndCanBeCleared() {
        val press = exercise("Press", defaultRest = 0)
        assertEquals(listOf(press), openStore().state.value.snapshot.exercises)

        store.saveExercise(press.copy(defaultRestSeconds = null))
        assertEquals(
            listOf(null),
            openStore().state.value.snapshot.exercises.map { it.defaultRestSeconds },
        )
    }
}
