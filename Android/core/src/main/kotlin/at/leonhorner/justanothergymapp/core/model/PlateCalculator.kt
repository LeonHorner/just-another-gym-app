package at.leonhorner.justanothergymapp.core.model

import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/** The plates to load for a weight. */
data class PlateBreakdown(
    val loading: PlateLoading,
    /** Plates per side or in total, depending on [loading], heaviest first. */
    val plates: List<Stack>,
    /** The weight to reach, as it is logged. */
    val targetWeight: Double,
    /**
     * The weight of the base and [plates], as it is logged. The nearest possible one if not
     * [isExact].
     */
    val achievableWeight: Double,
) {
    /** Identical plates. */
    data class Stack(val weight: Double, val count: Int)

    /** Positive when the plates weigh more than the target. */
    val difference: Double
        get() = achievableWeight - targetWeight

    /**
     * Smaller differences only come from rounding a weight to the shown decimals of the other unit.
     */
    val isExact: Boolean
        get() = abs(difference) <= 0.025
}

/** Whether plates are calculated. Assisted and body weight variants have none to load. */
val Variant.usesPlateCalculator: Boolean
    get() =
        plateLoading != null &&
            (weightKind == WeightKind.absolute || weightKind == WeightKind.added)

/**
 * The plates of [plateSet] for a logged weight. Total weights include the base weight, added ones
 * do not.
 */
fun Variant.plateBreakdown(loggedWeight: Double?, plateSet: PlateSet): PlateBreakdown? {
    val loading = plateLoading?.takeIf { usesPlateCalculator } ?: return null
    if (loggedWeight == null || !loggedWeight.isFinite()) return null
    val base = if (weightKind == WeightKind.absolute) normalizedBaseWeight ?: 0.0 else 0.0
    val sides = if (loading == PlateLoading.perSide) 2 else 1
    val stacks =
        PlateCalculator.plates(
            target = max(0.0, loggedWeight - base) / sides,
            plates =
                plateSet.usablePlates.map { plate ->
                    plate.copy(count = plate.count?.let { it / sides })
                },
        )
    val loaded = stacks.sumOf { it.weight * it.count }
    return PlateBreakdown(
        loading,
        stacks,
        loggedWeight,
        WeightMath.normalized(base + loaded * sides),
    )
}

/**
 * Finds plates for a weight. Of all combinations nearest to it, it takes the one with the heaviest
 * plates.
 */
internal object PlateCalculator {
    /**
     * Above this, the heaviest plates are loaded without a search, so that a typing mistake costs
     * no time.
     */
    private const val SEARCHED_KILOGRAMS = 500.0
    private const val MAXIMUM_STEPS = 200_000

    /** [plates] are available for one side, heaviest first. */
    fun plates(target: Double, plates: List<Plate>): List<PlateBreakdown.Stack> {
        var remaining = target
        val preloaded = plates.map { plate ->
            val needed = max(0, ceil((remaining - SEARCHED_KILOGRAMS) / plate.weight).toInt())
            min(needed, plate.count ?: needed).also { remaining -= it * plate.weight }
        }
        val left =
            plates.zip(preloaded) { plate, used ->
                plate.copy(count = plate.count?.let { it - used })
            }
        val searched = search(max(0.0, remaining), left)
        return plates.indices
            .map { PlateBreakdown.Stack(plates[it].weight, preloaded[it] + searched[it]) }
            .filter { it.count > 0 }
    }

    private fun search(target: Double, plates: List<Plate>): List<Int> {
        val heaviest = plates.firstOrNull() ?: return emptyList()
        // Whole numbers avoid rounding errors: thousandths of a pound, or grams.
        val isPounds = plates.all { WeightUnit.entryUnit(it.weight) == WeightUnit.lb }
        val scale = 1000 / (if (isPounds) KILOGRAMS_PER_POUND else 1.0)
        val amounts = plates.map { (it.weight * scale).roundToInt() }
        // One more plate than needed can be nearer than one less.
        val limit = ((target + heaviest.weight) * scale).toInt()
        val step =
            maxOf(
                amounts.fold(0, ::greatestCommonDivisor),
                (limit + MAXIMUM_STEPS - 1) / MAXIMUM_STEPS,
                1,
            )
        val sizes = amounts.map { (it.toDouble() / step).roundToInt() }

        // reachable[index] tells which sums the plates from index on can form.
        val reachable = MutableList(plates.size + 1) { BooleanArray(limit / step + 1) }
        reachable[plates.size][0] = true
        for (index in plates.indices.reversed()) {
            reachable[index] = sumsAdding(sizes[index], plates[index].count, reachable[index + 1])
        }

        val targetSum = target * scale / step
        var sum = 0
        for (candidate in reachable[0].indices) {
            // The small margin keeps the lower sum when both are equally near.
            if (reachable[0][candidate] && abs(candidate - targetSum) < abs(sum - targetSum) - 1e-6)
                sum = candidate
        }

        return plates.indices.map { index ->
            if (sizes[index] == 0) return@map 0
            var count = min(sum / sizes[index], plates[index].count ?: Int.MAX_VALUE)
            while (!reachable[index + 1][sum - count * sizes[index]]) count -= 1
            sum -= count * sizes[index]
            count
        }
    }

    private fun sumsAdding(size: Int, count: Int?, sums: BooleanArray): BooleanArray {
        if (size == 0) return sums
        val result = sums.copyOf()
        // How many of these plates each sum needs at least.
        val used = IntArray(sums.size)
        for (sum in size until sums.size) {
            if (!result[sum] && result[sum - size] && used[sum - size] < (count ?: Int.MAX_VALUE)) {
                result[sum] = true
                used[sum] = used[sum - size] + 1
            }
        }
        return result
    }

    private tailrec fun greatestCommonDivisor(a: Int, b: Int): Int =
        if (b == 0) a else greatestCommonDivisor(b, a % b)
}
