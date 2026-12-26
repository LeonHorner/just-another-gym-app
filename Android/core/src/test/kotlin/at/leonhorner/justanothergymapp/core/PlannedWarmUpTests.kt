package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.export.AIPlanProposalValidator
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import java.time.Instant
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test
import org.junit.jupiter.params.ParameterizedTest
import org.junit.jupiter.params.provider.CsvSource

class PlannedWarmUpTests {
    private val bench = Exercise(name = "Bench Press")
    private val row = Exercise(name = "Row")

    private fun planned(exercise: Exercise, warmUpSets: Int) =
        PlanExercise(exercise.id, 3, RepRange.HYPERTROPHY, warmUpSets = warmUpSets)

    @Test
    fun theNumberSurvivesABackup() {
        val exercise = planned(bench, warmUpSets = 2)

        val encoded = Json.encodeToString(exercise)

        assertEquals(exercise, Json.decodeFromString<PlanExercise>(encoded))
    }

    @Test
    fun theNumberIsZeroInABackupWithoutIt() {
        val legacy = """{"exerciseId":"${bench.id}","sets":3,"repRange":{"min":8,"max":12}}"""

        val decoded = Json.decodeFromString<PlanExercise>(legacy)

        assertEquals(planned(bench, warmUpSets = 0), decoded)
    }

    @ParameterizedTest
    @CsvSource(
        // The same day: names in any case, repeated in their order, new ones get 0.
        "push, bench press|Bench Press, 2|0",
        "Push, Bench Press|Curl, 2|0",
        // A renamed day and an exercise moved to another one.
        "Upper, Row, 3",
        "Pull, Row, 3",
        // More entries than planned before.
        "Pull, Bench Press|Bench Press, 1|0",
    )
    fun anImportedProposalKeepsTheNumberOfEveryExerciseThatStays(
        day: String,
        exercises: String,
        expected: String,
    ) {
        val current =
            PlanVersion(
                createdAt = Instant.EPOCH,
                days =
                    listOf(
                        TrainingDay(name = "Pull", exercises = listOf(planned(bench, 1))),
                        TrainingDay(
                            name = "Push",
                            exercises =
                                listOf(planned(bench, 2), planned(row, 3), planned(bench, 0)),
                        ),
                    ),
            )

        val actual = warmUpSetsAfter(day, exercises.split("|"), current)

        assertEquals(expected.split("|").map { it.toInt() }, actual)
    }

    @Test
    fun anImportedProposalHasNoWarmUpSetsWithoutAPlanBefore() {
        assertEquals(listOf(0), warmUpSetsAfter("Push", listOf("Bench Press"), null))
    }

    @Test
    fun anImportedProposalMatchesDaysWithTheSameNameInTheirOrder() {
        val current =
            PlanVersion(
                createdAt = Instant.EPOCH,
                days =
                    listOf(1, 2).map {
                        TrainingDay(name = "Upper", exercises = listOf(planned(bench, it)))
                    },
            )

        val actual = warmUpSetsAfter("Upper", listOf("Bench Press"), current, dayCount = 2)

        assertEquals(listOf(1, 2), actual)
    }

    private fun warmUpSetsAfter(
        day: String,
        names: List<String>,
        current: PlanVersion?,
        dayCount: Int = 1,
    ): List<Int> {
        val exercises =
            names.joinToString(",") {
                """{"exerciseName":"$it","sets":3,"repMin":8,"repMax":12,"reason":"Keep"}"""
            }
        val days =
            List(dayCount) { """{"name":"$day","exercises":[$exercises]}""" }.joinToString(",")
        val proposal =
            AIPlanProposalValidator.parseAndValidate(
                """{"formatVersion":1,"summary":"New","days":[$days]}"""
            )
        return AIPlanProposalValidator.apply(
                proposal,
                current,
                listOf(bench, row),
                Instant.EPOCH.plusSeconds(60),
            )
            .planVersion
            .days
            .flatMap { it.exercises }
            .map { it.warmUpSets }
    }
}
