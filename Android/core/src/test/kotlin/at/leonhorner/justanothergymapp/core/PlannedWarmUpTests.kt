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

class PlannedWarmUpTests {
    private val bench = Exercise(name = "Bench Press")
    private val row = Exercise(name = "Row")

    private fun planned(exercise: Exercise, warmUpSets: Int) =
        PlanExercise(exercise.id, 3, RepRange.HYPERTROPHY, warmUpSets = warmUpSets)

    @Test
    fun theNumberSurvivesABackupAndIsZeroInOlderOnes() {
        val exercise = planned(bench, warmUpSets = 2)
        assertEquals(
            exercise,
            Json.decodeFromString<PlanExercise>(Json.encodeToString(exercise)),
        )

        val legacy = """{"exerciseId":"${bench.id}","sets":3,"repRange":{"min":8,"max":12}}"""
        assertEquals(planned(bench, warmUpSets = 0), Json.decodeFromString<PlanExercise>(legacy))
    }

    @Test
    fun anImportedProposalKeepsTheNumberOfEveryExerciseThatStays() {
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

        assertEquals(
            listOf(2, 0),
            warmUpSetsAfter("push", listOf("bench press", "Bench Press"), current),
        )
        assertEquals(listOf(2, 0), warmUpSetsAfter("Push", listOf("Bench Press", "Curl"), current))
        // Renamed days and moved exercises.
        assertEquals(listOf(3), warmUpSetsAfter("Upper", listOf("Row"), current))
        assertEquals(listOf(3), warmUpSetsAfter("Pull", listOf("Row"), current))
        // More entries than planned before, and no plan at all.
        assertEquals(
            listOf(1, 0),
            warmUpSetsAfter("Pull", listOf("Bench Press", "Bench Press"), current),
        )
        assertEquals(listOf(0), warmUpSetsAfter("Push", listOf("Bench Press"), null))

        // Days with the same name are matched in their order.
        val upper =
            current.copy(
                days =
                    listOf(1, 2).map {
                        TrainingDay(name = "Upper", exercises = listOf(planned(bench, it)))
                    }
            )
        assertEquals(
            listOf(1, 2),
            warmUpSetsAfter("Upper", listOf("Bench Press"), upper, dayCount = 2),
        )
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
