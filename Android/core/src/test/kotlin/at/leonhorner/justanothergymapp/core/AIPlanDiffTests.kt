package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.export.AIPlanChangeKind
import at.leonhorner.justanothergymapp.core.export.AIPlanDiff
import at.leonhorner.justanothergymapp.core.export.AIPlanProposal
import at.leonhorner.justanothergymapp.core.export.AIPlanProposalDay
import at.leonhorner.justanothergymapp.core.export.AIPlanProposalExercise
import at.leonhorner.justanothergymapp.core.export.AIPlanProposalValidator
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import java.time.Instant
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Test

class AIPlanDiffTests {
    private val press = Exercise(name = "Chest Press")
    private val row = Exercise(name = "Cable Row")
    private val squat = Exercise(name = "Squat")

    private fun day(name: String, exercise: Exercise) =
        TrainingDay(
            name = name,
            exercises = listOf(PlanExercise(exercise.id, 3, RepRange.HYPERTROPHY)),
        )

    private fun proposedDay(name: String, exercise: Exercise) =
        AIPlanProposalDay(
            name = name,
            exercises =
                listOf(
                    AIPlanProposalExercise(
                        exerciseName = exercise.name,
                        sets = 3,
                        repMin = 8,
                        repMax = 12,
                        reason = "Keep",
                    )
                ),
        )

    private fun diff(proposed: List<AIPlanProposalDay>, current: List<TrainingDay>): AIPlanDiff =
        AIPlanProposalValidator.diff(
            proposal = AIPlanProposal(summary = "Review", days = proposed),
            currentVersion =
                PlanVersion(createdAt = Instant.parse("2026-12-20T12:00:00Z"), days = current),
            exercises = listOf(press, row, squat),
        )

    @Test
    fun daysWithTheSameNameAreComparedInTheirOrder() {
        val result =
            diff(
                proposed =
                    listOf(
                        proposedDay("Upper", press),
                        proposedDay("Lower", squat),
                        proposedDay("Upper", row),
                    ),
                current = listOf(day("Upper", press), day("Lower", squat), day("Upper", row)),
            )

        assertEquals(listOf("Upper", "Lower", "Upper"), result.days.map { it.name })
        assertFalse(result.hasChanges)
    }

    @Test
    fun aDayNameThatTheProposalRepeatsOnceMoreIsANewDay() {
        val result =
            diff(
                proposed = listOf(proposedDay("Upper", press), proposedDay("Upper", row)),
                current = listOf(day("Upper", press)),
            )

        assertEquals(listOf(false, true), result.days.map { it.isNewDay })
        assertEquals(
            listOf(AIPlanChangeKind.unchanged),
            result.days.first().changes.map { it.kind },
        )
    }

    @Test
    fun aDayNameThatTheProposalRepeatsOnceLessIsARemovedDay() {
        val result =
            diff(
                proposed = listOf(proposedDay("Upper", press)),
                current = listOf(day("Upper", press), day("Upper", row)),
            )

        assertEquals(listOf(false, true), result.days.map { it.isRemovedDay })
        assertEquals(listOf("Cable Row"), result.days.last().changes.map { it.exerciseName })
    }

    @Test
    fun dayNamesAreComparedWithoutCaseAndSurroundingSpaces() {
        val result =
            diff(
                proposed = listOf(proposedDay(" upper ", press)),
                current = listOf(day("Upper", press)),
            )

        assertEquals(listOf(false), result.days.map { it.isNewDay })
        assertFalse(result.hasChanges)
    }
}
