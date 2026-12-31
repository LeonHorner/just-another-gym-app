package at.leonhorner.justanothergymapp.core.statistics

import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.TrainingDay

/** A muscle group with the working sets that a training day or plan provides for it. */
data class PlannedMuscle(
    val muscle: String,
    /** Primary counts `1.0`, secondary counts `0.5`, as in [StatisticsEngine.muscleVolume]. */
    val workingSets: Double,
    /** Whether at least one exercise trains the group as a primary muscle. */
    val isPrimary: Boolean,
)

/** The muscle groups of this day, most working sets first. */
fun TrainingDay.plannedMuscles(library: List<Exercise>): List<PlannedMuscle> =
    plannedMuscles(exercises, library)

/** The muscle groups of all days together, each day trained once. Most working sets first. */
fun PlanVersion.plannedMuscles(library: List<Exercise>): List<PlannedMuscle> =
    plannedMuscles(days.flatMap { it.exercises }, library)

private fun plannedMuscles(
    planned: List<PlanExercise>,
    library: List<Exercise>,
): List<PlannedMuscle> {
    val exerciseById = library.associateBy { it.id }
    val totals = HashMap<String, PlannedMuscle>()

    fun add(sets: Double, muscle: String, isPrimary: Boolean) {
        val total = totals[muscle] ?: PlannedMuscle(muscle, workingSets = 0.0, isPrimary = false)
        totals[muscle] =
            total.copy(
                workingSets = total.workingSets + sets,
                isPrimary = total.isPrimary || isPrimary,
            )
    }

    for (entry in planned) {
        if (entry.sets <= 0) continue
        val exercise = exerciseById[entry.exerciseId] ?: continue
        // An imported exercise can list a muscle twice or as both.
        val primary = exercise.primaryMuscles.toSet()
        for (muscle in primary) add(entry.sets.toDouble(), muscle, isPrimary = true)
        for (muscle in exercise.secondaryMuscles.toSet() - primary) {
            add(entry.sets * 0.5, muscle, isPrimary = false)
        }
    }
    // Halves add up exactly, so the sums can be compared directly.
    return totals.values.sortedWith(
        compareByDescending<PlannedMuscle> { it.workingSets }.thenBy { it.muscle }
    )
}
