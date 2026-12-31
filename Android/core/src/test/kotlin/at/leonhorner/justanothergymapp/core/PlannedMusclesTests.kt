package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.statistics.PlannedMuscle
import at.leonhorner.justanothergymapp.core.statistics.plannedMuscles
import java.time.Instant
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test

class PlannedMusclesTests {
    private val benchPress =
        Exercise(
            name = "Bench Press",
            primaryMuscles = listOf("Chest"),
            secondaryMuscles = listOf("Triceps", "Front Delts"),
        )
    private val pushdown = Exercise(name = "Pushdown", primaryMuscles = listOf("Triceps"))
    private val row =
        Exercise(
            name = "Row",
            primaryMuscles = listOf("Back"),
            secondaryMuscles = listOf("Biceps"),
        )
    private val unlabeled = Exercise(name = "Stretching")
    private val library = listOf(benchPress, pushdown, row, unlabeled)

    private fun planned(
        exercise: Exercise,
        sets: Int,
        warmUpSets: Int = 0,
        superset: Int? = null,
    ) =
        PlanExercise(
            exerciseId = exercise.id,
            sets = sets,
            repRange = RepRange.HYPERTROPHY,
            supersetGroup = superset,
            warmUpSets = warmUpSets,
        )

    private fun muscles(vararg exercises: PlanExercise) =
        TrainingDay(name = "Day", exercises = exercises.toList()).plannedMuscles(library)

    @Test
    fun `primary muscles count fully, secondary muscles half, warm-up sets not at all`() {
        assertEquals(
            listOf(
                PlannedMuscle("Chest", 3.0, isPrimary = true),
                PlannedMuscle("Front Delts", 1.5, isPrimary = false),
                PlannedMuscle("Triceps", 1.5, isPrimary = false),
            ),
            muscles(planned(benchPress, sets = 3, warmUpSets = 2)),
        )
    }

    @Test
    fun `exercises for the same muscle add up, and one primary exercise makes it primary`() {
        val expected =
            listOf(
                PlannedMuscle("Triceps", 5.5, isPrimary = true),
                PlannedMuscle("Chest", 3.0, isPrimary = true),
                PlannedMuscle("Front Delts", 1.5, isPrimary = false),
            )
        assertEquals(expected, muscles(planned(benchPress, 3), planned(pushdown, 4)))
        assertEquals(expected, muscles(planned(pushdown, 4), planned(benchPress, 3)))
    }

    @Test
    fun `exercises of a superset count like single ones`() {
        val superset = muscles(planned(row, 3, superset = 1), planned(pushdown, 3, superset = 1))
        assertEquals(muscles(planned(row, 3), planned(pushdown, 3)), superset)
        assertEquals(listOf("Back", "Triceps", "Biceps"), superset.map { it.muscle })
    }

    @Test
    fun `a muscle listed as primary and secondary, or twice, counts once as primary`() {
        val exercise =
            Exercise(
                name = "Imported",
                primaryMuscles = listOf("Chest", "Chest"),
                secondaryMuscles = listOf("Chest", "Triceps", "Triceps"),
            )
        assertEquals(
            listOf(
                PlannedMuscle("Chest", 2.0, isPrimary = true),
                PlannedMuscle("Triceps", 1.0, isPrimary = false),
            ),
            TrainingDay(name = "Day", exercises = listOf(planned(exercise, 2)))
                .plannedMuscles(listOf(exercise)),
        )
    }

    @Test
    fun `without exercises, muscles or working sets nothing is trained`() {
        val nothing = emptyList<PlannedMuscle>()
        assertEquals(nothing, muscles())
        assertEquals(nothing, muscles(planned(unlabeled, 3)))
        assertEquals(nothing, muscles(planned(row, 0)))
        assertEquals(nothing, muscles(planned(Exercise(name = "Deleted"), 3)))
        assertEquals(nothing, PlanVersion(createdAt = Instant.EPOCH).plannedMuscles(library))
    }

    @Test
    fun `the plan adds up all days, including an empty one`() {
        val version =
            PlanVersion(
                createdAt = Instant.EPOCH,
                days =
                    listOf(
                        TrainingDay(name = "Push", exercises = listOf(planned(benchPress, 3))),
                        TrainingDay(name = "Rest"),
                        TrainingDay(
                            name = "Arms",
                            exercises = listOf(planned(pushdown, 2), planned(benchPress, 1)),
                        ),
                    ),
            )
        assertEquals(
            listOf(
                PlannedMuscle("Chest", 4.0, isPrimary = true),
                PlannedMuscle("Triceps", 4.0, isPrimary = true),
                PlannedMuscle("Front Delts", 2.0, isPrimary = false),
            ),
            version.plannedMuscles(library),
        )
    }
}
