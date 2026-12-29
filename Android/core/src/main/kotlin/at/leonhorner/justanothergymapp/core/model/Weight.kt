package at.leonhorner.justanothergymapp.core.model

import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.round
import kotlinx.serialization.Serializable

/** Unit in which weights are shown and entered. Stored weights are always in kilograms. */
@Serializable
enum class WeightUnit(val rawValue: String) {
    kg("kg"),
    lb("lb");

    companion object
}

/** How load is interpreted for a variant. */
@Serializable
enum class WeightKind(val rawValue: String) {
    /** External load (machine stack, barbell, dumbbell). */
    absolute("absolute"),

    /** Body weight plus external load (e.g., weighted dips or pull-ups). */
    added("added"),

    /** Body weight minus machine assistance (less assistance = heavier load). */
    assisted("assisted"),

    /** Body weight only without external load. */
    bodyweight("bodyweight"),
}

/** Deterministic floating-point-safe arithmetic for weights, steps, and discrete stacks. */
object WeightMath {
    /** Tolerance used when comparing weights to avoid binary float artifacts. */
    const val EPSILON: Double = 1e-6

    /** Returns whether two weights are equal within [EPSILON]. */
    fun areEqual(lhs: Double, rhs: Double): Boolean = abs(lhs - rhs) <= EPSILON

    /** Whether [weight] is less **load** than [other] (for `assisted`, more assistance). */
    fun isLighterLoad(weight: Double, other: Double, kind: WeightKind): Boolean =
        if (kind == WeightKind.assisted) weight > other + EPSILON else weight < other - EPSILON

    /** Cleans tiny IEEE-754 representation noise (e.g. `57.50000000000001` -> `57.5`). */
    fun normalized(value: Double): Double {
        // Ten decimals keep the exact equivalent of weights in pounds.
        val scale = 10_000_000_000.0
        val rounded = round(value * scale) / scale
        return if (rounded == -0.0) 0.0 else rounded
    }

    /**
     * Whether an entered weight is so far above [reference] that it is probably a typing mistake.
     * Without a reference only weights above 500 are.
     */
    fun isUnusuallyHigh(weight: Double, reference: Double?): Boolean =
        if (reference == null || reference <= 0.0) weight > 500.0
        else weight > reference * 2 && weight > reference + 20

    /**
     * Computes one progression step up in **load** (for [WeightKind.assisted], lowers assistance).
     */
    fun nextLoadWeight(
        from: Double,
        kind: WeightKind,
        step: Double?,
        availableWeights: List<Double>?,
    ): Double? {
        if (kind == WeightKind.bodyweight) return null
        return if (kind == WeightKind.assisted) {
            shiftDown(from = from, step = step, availableWeights = availableWeights)
        } else {
            shiftUp(from = from, step = step, availableWeights = availableWeights)
        }
    }

    /**
     * Computes one progression step down in **load** (for [WeightKind.assisted], increases
     * assistance).
     */
    fun previousLoadWeight(
        from: Double,
        kind: WeightKind,
        step: Double?,
        availableWeights: List<Double>?,
    ): Double? {
        if (kind == WeightKind.bodyweight) return null
        return if (kind == WeightKind.assisted) {
            shiftUp(from = from, step = step, availableWeights = availableWeights)
        } else {
            shiftDown(from = from, step = step, availableWeights = availableWeights)
        }
    }

    /** Rounds [target] to the nearest allowed weight; exact ties round down. */
    fun roundToNearest(
        target: Double,
        step: Double?,
        availableWeights: List<Double>?,
    ): Double? {
        val weights = sortedUnique(availableWeights)
        if (!weights.isNullOrEmpty()) {
            return nearestEntry(to = target, sorted = weights)
        }
        if (step == null || step <= 0.0) {
            return max(0.0, normalized(target))
        }
        val ratio = target / step
        // Subtract a tiny epsilon before flooring (ratio + 0.5) so exact halves round down.
        val units = floor(ratio + 0.5 - 1e-9)
        return max(0.0, normalized(units * step))
    }

    /** Returns sorted unique non-negative available weights, if provided. */
    fun sortedUnique(availableWeights: List<Double>?): List<Double>? {
        if (availableWeights.isNullOrEmpty()) return null
        val sorted = availableWeights.filter { it >= 0.0 && it.isFinite() }.sorted()
        val unique = ArrayList<Double>(sorted.size)
        for (value in sorted) {
            if (unique.isNotEmpty() && areEqual(unique.last(), value)) continue
            unique.add(normalized(value))
        }
        return unique.ifEmpty { null }
    }

    private fun shiftUp(
        from: Double,
        step: Double?,
        availableWeights: List<Double>?,
    ): Double {
        val weights = sortedUnique(availableWeights)
        if (weights != null) {
            return weights.firstOrNull { it > from + EPSILON }
                ?: weights.lastOrNull()
                ?: normalized(from)
        }
        if (step != null && step > 0.0) {
            return normalized(from + step)
        }
        return normalized(from)
    }

    private fun shiftDown(
        from: Double,
        step: Double?,
        availableWeights: List<Double>?,
    ): Double {
        val weights = sortedUnique(availableWeights)
        if (weights != null) {
            return weights.lastOrNull { it < from - EPSILON }
                ?: weights.firstOrNull()
                ?: max(0.0, normalized(from))
        }
        if (step != null && step > 0.0) {
            return max(0.0, normalized(from - step))
        }
        return max(0.0, normalized(from))
    }

    private fun nearestEntry(to: Double, sorted: List<Double>): Double {
        var best = sorted.firstOrNull() ?: return max(0.0, normalized(to))
        var bestDistance = abs(best - to)
        for (index in 1 until sorted.size) {
            val candidate = sorted[index]
            val distance = abs(candidate - to)
            // Strict '<' keeps the lower candidate on exact ties because `sorted` is ascending.
            if (distance + EPSILON < bestDistance) {
                best = candidate
                bestDistance = distance
            }
        }
        return best
    }
}
