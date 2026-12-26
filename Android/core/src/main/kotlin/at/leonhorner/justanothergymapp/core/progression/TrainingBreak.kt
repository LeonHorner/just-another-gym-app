package at.leonhorner.justanothergymapp.core.progression

import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import java.time.Duration
import java.time.Instant
import java.util.UUID

/** Time since an exercise and its primary muscles were last trained, in whole days. */
data class TrainingBreak(
    val exerciseDays: Int,
    /** Never more than [exerciseDays], because the exercise trains its muscles itself. */
    val muscleDays: Int,
) {
    val exerciseWeeks: Int
        get() = exerciseDays / 7

    /** Strength fades slowly, so shortly after the last session nothing changes. */
    val pausesProgress: Boolean
        get() = exerciseDays > 14

    /** Share of the weight to take off, or `null` while the muscles are still trained enough. */
    val weightReduction: Double?
        get() =
            when {
                muscleDays > 42 -> 0.2
                muscleDays > 21 -> 0.1
                else -> null
            }
}

/**
 * Break of [exerciseId] until [now], in any variant and on any day. `null` if it was never done.
 * Days are rounded, so the time of day does not matter. Without primary muscles only the exercise
 * itself counts.
 */
fun List<WorkoutSession>.trainingBreak(
    exerciseId: UUID,
    exercises: List<Exercise>,
    variants: List<Variant>,
    now: Instant,
): TrainingBreak? {
    val muscles = exercises.firstOrNull { it.id == exerciseId }?.muscleKeys.orEmpty()
    val sameMuscle = exercises.filter { it.muscleKeys.any(muscles::contains) }.map { it.id }.toSet()
    val exerciseDays = daysSince(setOf(exerciseId), variants, now) ?: return null
    val muscleDays = daysSince(sameMuscle + exerciseId, variants, now) ?: exerciseDays
    return TrainingBreak(exerciseDays, muscleDays)
}

private val Exercise.muscleKeys: List<String>
    get() = primaryMuscles.map { it.lowercase() }

private fun List<WorkoutSession>.daysSince(
    exerciseIds: Set<UUID>,
    variants: List<Variant>,
    now: Instant,
): Int? {
    val variantIds = variants.filter { it.exerciseId in exerciseIds }.map { it.id }.toSet()
    val last =
        filter { session ->
            session.exercises.any { exercise ->
                exercise.variantId in variantIds && exercise.sets.any { it.type == SetType.working }
            }
        }
            .maxOfOrNull { it.startedAt } ?: return null
    val hours = Duration.between(last, now).toHours().coerceAtLeast(0)
    return ((hours + 12) / 24).toInt()
}
