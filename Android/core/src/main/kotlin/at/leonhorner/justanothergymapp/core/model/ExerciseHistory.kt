package at.leonhorner.justanothergymapp.core.model

import java.util.UUID
import kotlin.math.abs

/** The working sets of one variant in one workout. */
data class ExerciseHistoryEntry(
    val session: WorkoutSession,
    val variantId: UUID,
    val sets: List<WorkoutSet>,
    /**
     * The best set of the variant, in the workout that reached it first. `null` in all others and
     * while the variant has only one workout.
     */
    val bestSet: WorkoutSet?,
)

/**
 * All workouts with one of [variants], newest first. Each variant has its own best set, because
 * weights of different equipment are not comparable.
 */
fun List<WorkoutSession>.exerciseHistory(variants: List<Variant>): List<ExerciseHistoryEntry> {
    val kinds = variants.associate { it.id to it.weightKind }
    val uses = sortedByDescending {
        it.startedAt
    }
        .flatMap { session ->
            session.exercises
                .filter { it.variantId in kinds }
                .groupBy({ it.variantId }) { exercise ->
                    exercise.sets.filter { it.type == SetType.working }
                }
                .map { (variantId, sets) ->
                    ExerciseHistoryEntry(session, variantId, sets.flatten(), bestSet = null)
                }
                .filter { it.sets.isNotEmpty() }
        }

    val best = mutableMapOf<UUID, Pair<Int, WorkoutSet>>()
    for ((index, use) in uses.withIndex().reversed()) {
        val kind = kinds.getValue(use.variantId)
        for (set in use.sets.filter { it.isComparable(kind) }) {
            val current = best[use.variantId]?.second
            if (current == null || set.isBetterThan(current, kind)) {
                best[use.variantId] = index to set
            }
        }
    }
    val workoutCounts = uses.groupingBy { it.variantId }.eachCount()

    return uses.mapIndexed { index, use ->
        val mark =
            best[use.variantId]?.takeIf {
                it.first == index && workoutCounts.getValue(use.variantId) > 1
            }
        use.copy(bestSet = mark?.second)
    }
}

private fun WorkoutSet.isComparable(kind: WeightKind): Boolean =
    (reps ?: 0) > 0 && (kind == WeightKind.bodyweight || weight != null)

/** More load, or more repetitions with the same load. Less assistance is more load. */
private fun WorkoutSet.isBetterThan(other: WorkoutSet, kind: WeightKind): Boolean {
    val difference = (weight ?: 0.0) - (other.weight ?: 0.0)
    val gain =
        when (kind) {
            WeightKind.absolute,
            WeightKind.added -> difference
            WeightKind.assisted -> -difference
            WeightKind.bodyweight -> 0.0
        }
    return if (abs(gain) <= WeightMath.EPSILON) (reps ?: 0) > (other.reps ?: 0) else gain > 0
}
