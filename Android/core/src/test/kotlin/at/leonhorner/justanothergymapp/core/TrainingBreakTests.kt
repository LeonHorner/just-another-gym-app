package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.core.progression.TrainingBreak
import at.leonhorner.justanothergymapp.core.progression.trainingBreak
import java.time.Duration
import java.time.Instant
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Test

class TrainingBreakTests {
    private val now = Instant.parse("2026-12-22T10:00:00Z")
    private val bench = Exercise(name = "Bench press", primaryMuscles = listOf("Chest"))
    private val incline = Exercise(name = "Incline press", primaryMuscles = listOf("chest"))
    private val row = Exercise(name = "Row", primaryMuscles = listOf("Back"))
    private val custom = Exercise(name = "Custom")
    private val exercises = listOf(bench, incline, row, custom)
    private val barbell = Variant(exerciseId = bench.id, equipment = "Barbell")
    private val machine = Variant(exerciseId = bench.id, equipment = "Machine")
    private val variants =
        listOf(barbell, machine) +
            listOf(incline, row, custom).map { Variant(exerciseId = it.id, equipment = "Bar") }

    private fun session(variant: Variant, hoursAgo: Long, type: SetType = SetType.working) =
        WorkoutSession(
            startedAt = now.minus(Duration.ofHours(hoursAgo)),
            exercises =
                listOf(
                    SessionExercise(
                        variantId = variant.id,
                        sets = listOf(WorkoutSet(type, 60.0, 10)),
                    )
                ),
        )

    private fun variantOf(exercise: Exercise) = variants.last { it.exerciseId == exercise.id }

    private fun breakOf(exercise: Exercise, vararg sessions: WorkoutSession) =
        sessions.toList().trainingBreak(exercise.id, exercises, variants, now)

    @Test
    fun everyVariantOfTheExerciseCounts() {
        val sessions = arrayOf(session(barbell, 40 * 24), session(machine, 30 * 24))

        assertEquals(TrainingBreak(30, 30), breakOf(bench, *sessions))
    }

    @Test
    fun anotherExerciseForTheSamePrimaryMuscleKeepsTheMuscleTrained() {
        val sessions =
            arrayOf(
                session(barbell, 40 * 24),
                session(variantOf(incline), 5 * 24),
                session(variantOf(row), 24),
            )

        assertEquals(TrainingBreak(40, 5), breakOf(bench, *sessions))
    }

    @Test
    fun withoutPrimaryMusclesOnlyTheExerciseCounts() {
        val sessions = arrayOf(session(variantOf(custom), 40 * 24), session(barbell, 24))

        assertEquals(TrainingBreak(40, 40), breakOf(custom, *sessions))
    }

    @Test
    fun theTimeOfDayDoesNotMatter() {
        assertEquals(14, breakOf(bench, session(barbell, 14 * 24 + 10))?.exerciseDays)
        assertEquals(15, breakOf(bench, session(barbell, 15 * 24 - 10))?.exerciseDays)
    }

    @Test
    fun warmUpsAndOtherExercisesAreNoHistory() {
        val sessions =
            arrayOf(session(barbell, 24, SetType.warmUp), session(variantOf(incline), 24))

        assertNull(breakOf(bench, *sessions))
    }
}
