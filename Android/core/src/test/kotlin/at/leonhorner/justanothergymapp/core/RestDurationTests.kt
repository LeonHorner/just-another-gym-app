package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.export.BackupCodec
import at.leonhorner.justanothergymapp.core.export.BackupDocument
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.RestDuration
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.restSecondsOf
import java.time.Instant
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test

class RestDurationTests {
    private data class Case(
        val session: Int?,
        val plan: Int?,
        val exercise: Int?,
        val expected: Int,
    )

    @Test
    fun theMostSpecificRestWins() {
        val cases =
            listOf(
                Case(session = 30, plan = 60, exercise = 120, expected = 30),
                Case(session = 30, plan = 60, exercise = null, expected = 30),
                Case(session = 30, plan = null, exercise = 120, expected = 30),
                Case(session = 30, plan = null, exercise = null, expected = 30),
                Case(session = null, plan = 60, exercise = 120, expected = 60),
                Case(session = null, plan = 60, exercise = null, expected = 60),
                Case(session = null, plan = null, exercise = 120, expected = 120),
                Case(session = null, plan = null, exercise = null, expected = 90),
                // No rest is a choice, not a missing value.
                Case(session = 0, plan = 60, exercise = 120, expected = 0),
                Case(session = null, plan = 0, exercise = 120, expected = 0),
                Case(session = null, plan = null, exercise = 0, expected = 0),
            )
        for (case in cases) {
            val rest = RestDuration.resolve(case.session, case.plan, case.exercise)
            assertEquals(case.expected, rest, case.toString())
        }
    }

    @Test
    fun aChangedDefaultReachesPlanEntriesWithoutTheirOwnRestOnly() {
        val press = Exercise(name = "Bench Press", defaultRestSeconds = 120)
        val entries = listOf(null, 60).map { PlanExercise(press.id, 3, RepRange.HYPERTROPHY, it) }
        fun rests(vararg exercises: Exercise) = entries.map(exercises.toList()::restSecondsOf)

        assertEquals(listOf(120, 60), rests(press))
        assertEquals(listOf(180, 60), rests(press.copy(defaultRestSeconds = 180)))
        assertEquals(listOf(90, 60), rests(press.copy(defaultRestSeconds = null)))
        // The exercise was deleted.
        assertEquals(listOf(90, 60), rests())
    }

    @Test
    fun aBackupKeepsTheDefaultRestAndLeavesOutAnUnsetOne() {
        val exercises =
            listOf(Exercise(name = "Bench Press", defaultRestSeconds = 150), Exercise(name = "Row"))
        val json =
            BackupCodec.encode(
                BackupDocument(
                    exportedAt = Instant.parse("2026-12-20T12:00:00Z"),
                    weightUnit = WeightUnit.kg,
                    exercises = exercises,
                )
            )
        assertEquals(exercises, BackupCodec.decode(json).exercises)
        assertEquals(1, Regex("defaultRestSeconds").findAll(json).count())
    }
}
