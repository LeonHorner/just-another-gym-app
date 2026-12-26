package at.leonhorner.justanothergymapp.training

import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightMath

enum class SetInputProblem {
    MissingWeight,
    MissingReps,
}

/** What has to be entered before a set can be logged, and which values are offered for it. */
object SetInputRules {
    /** The first missing value, or `null` when the set is complete. A weight of 0 is allowed. */
    fun problem(weight: Double?, reps: Int?, kind: WeightKind): SetInputProblem? =
        when {
            kind != WeightKind.bodyweight && weight == null -> SetInputProblem.MissingWeight
            (reps ?: 0) <= 0 -> SetInputProblem.MissingReps
            else -> null
        }

    /**
     * Up to five weights around [base]. Without a base only fixed weights are offered, because
     * guessing a starting weight does not help.
     */
    fun quickWeights(base: Double?, step: Double, availableWeights: List<Double>?): List<Double> {
        val fixed = WeightMath.sortedUnique(availableWeights)
        if (fixed != null) {
            val nearest =
                base?.let { fixed.indexOf(WeightMath.roundToNearest(it, null, fixed)) } ?: 0
            val start =
                (nearest - 2).coerceIn(0, (fixed.size - QUICK_WEIGHT_COUNT).coerceAtLeast(0))
            return fixed.drop(start).take(QUICK_WEIGHT_COUNT)
        }
        if (base == null) return emptyList()
        return (-2..2)
            .map { WeightMath.normalized((base + it * step).coerceAtLeast(0.0)) }
            .distinct()
    }

    /**
     * Repetitions offered as quick picks, in ascending order. Working sets get their target range,
     * a wide one in even steps that end with its maximum. The range does not apply to warm-up sets.
     */
    fun quickReps(type: SetType, range: RepRange): List<Int> {
        if (type != SetType.working) return listOf(6, 8, 10, 12, 15)
        val span = range.max - range.min
        val step = maxOf(1, (span + MAX_QUICK_REPS - 2) / (MAX_QUICK_REPS - 1))
        return (range.min until range.max step step) + range.max
    }

    private const val QUICK_WEIGHT_COUNT = 5
    private const val MAX_QUICK_REPS = 8
}
