@file:UseSerializers(UuidSerializer::class, InstantIso8601Serializer::class)

package at.leonhorner.justanothergymapp.core.model

import java.time.Duration
import java.time.Instant
import java.util.UUID
import kotlin.math.floor
import kotlinx.serialization.Serializable
import kotlinx.serialization.UseSerializers

/** Where a body weight entry comes from. */
@Serializable
enum class BodyWeightSource {
    /**
     * Read from Apple Health or Health Connect. The id of the entry is the id of the record there.
     */
    health
}

/** A measured body weight. */
@Serializable
data class BodyWeightEntry(
    val id: UUID = UUID.randomUUID(),
    val measuredAt: Instant,
    /** Body weight in kilograms. */
    val weight: Double,
    /** `null` for an entry made in the app. */
    val source: BodyWeightSource? = null,
) {
    companion object {
        /** Weights in kilograms that can be logged. */
        val VALID_WEIGHTS: ClosedFloatingPointRange<Double> = 20.0..500.0

        fun isValid(weight: Double): Boolean = weight.isFinite() && weight in VALID_WEIGHTS
    }
}

/** Time span of the body weight history. */
enum class BodyWeightPeriod(internal val days: Long?) {
    FOUR_WEEKS(28),
    TWELVE_WEEKS(84),
    ALL(null),
}

/** Queries on logged body weights. The entries can have any order. */
object BodyWeightLog {
    /** The newest entry, or with [notAfter] the newest one that is not later. */
    fun latest(entries: List<BodyWeightEntry>, notAfter: Instant? = null): BodyWeightEntry? =
        entries
            .filter { notAfter == null || it.measuredAt <= notAfter }
            .maxByOrNull { it.measuredAt }

    /** Entries of the period before [now], oldest first. */
    fun entries(
        entries: List<BodyWeightEntry>,
        period: BodyWeightPeriod,
        now: Instant,
    ): List<BodyWeightEntry> {
        val start = period.days?.let { now.minus(Duration.ofDays(it)) }
        return entries.filter { start == null || it.measuredAt >= start }.sortedBy { it.measuredAt }
    }

    /**
     * Difference in kilograms between the last and the first entry of the period, or `null` with
     * fewer than two.
     */
    fun change(entries: List<BodyWeightEntry>, period: BodyWeightPeriod, now: Instant): Double? {
        val relevant = entries(entries, period, now)
        return if (relevant.size > 1) relevant.last().weight - relevant.first().weight else null
    }

    /** The entry to use for a workout: the one measured closest to its end, before or after it. */
    fun entryForWorkout(endedAt: Instant, entries: List<BodyWeightEntry>): BodyWeightEntry? =
        entries.minByOrNull {
            Duration.between(it.measuredAt, endedAt).abs()
        }

    /**
     * Kilograms moved in total including the body, or `null` when the body weight says nothing
     * about the load.
     */
    fun totalLoad(kind: WeightKind, loggedWeight: Double?, bodyWeight: Double): Double? =
        when (kind) {
            WeightKind.absolute -> null
            WeightKind.bodyweight -> bodyWeight
            WeightKind.added -> bodyWeight + (loggedWeight ?: 0.0)
            WeightKind.assisted -> maxOf(0.0, bodyWeight - (loggedWeight ?: 0.0))
        }
}

/** Rough estimate of the energy used by strength training, without any measurement. */
object WorkoutEnergyEstimator {
    /**
     * Metabolic equivalent of resistance training with multiple exercises and 8 to 15 repetitions
     * (Compendium of Physical Activities, code 02054).
     */
    private const val STRENGTH_TRAINING_MET = 3.5

    /**
     * One metabolic equivalent is the energy used at rest, about 1 kcal per kilogram and hour. It
     * is subtracted, because active energy does not contain it.
     */
    private const val RESTING_MET = 1.0

    /**
     * Most time that counts per logged set, averaged over the whole workout, so that waiting does
     * not add energy.
     */
    private const val MAXIMUM_SECONDS_PER_SET = 240

    /**
     * Active kilocalories as a whole number, or `null` without a usable duration, set or body
     * weight. [setCount] contains all logged sets, warm-up sets included, because they take time as
     * well.
     */
    internal fun activeKilocalories(
        durationSeconds: Int?,
        setCount: Int,
        bodyWeight: Double,
    ): Int? {
        if (durationSeconds == null || durationSeconds <= 0) return null
        if (!BodyWeightEntry.isValid(bodyWeight)) return null
        val countedSeconds = minOf(durationSeconds, setCount * MAXIMUM_SECONDS_PER_SET)
        val kilocalories =
            (STRENGTH_TRAINING_MET - RESTING_MET) * bodyWeight * countedSeconds / 3600.0
        return floor(kilocalories + 0.5).toInt().takeIf { it > 0 }
    }

    /** The estimate for a workout, or `null` without a usable duration, set or body weight. */
    fun estimate(
        session: WorkoutSession,
        bodyWeights: List<BodyWeightEntry>,
    ): WorkoutEnergyEstimate? {
        val end = session.startedAt.plusSeconds((session.durationSeconds ?: 0).toLong())
        val entry = BodyWeightLog.entryForWorkout(end, bodyWeights) ?: return null
        val setCount = session.exercises.sumOf { it.sets.size }
        val kilocalories =
            activeKilocalories(session.durationSeconds, setCount, entry.weight) ?: return null
        return WorkoutEnergyEstimate(
            kilocalories = kilocalories,
            bodyWeight = entry,
            isBodyWeightOutdated = Duration.between(entry.measuredAt, end).abs() > OUTDATED_AFTER,
        )
    }

    /** A body weight further away from the workout than this makes the estimate less accurate. */
    private val OUTDATED_AFTER = Duration.ofDays(30)
}

/** Estimated active energy of a workout and the body weight it is based on. */
data class WorkoutEnergyEstimate(
    val kilocalories: Int,
    val bodyWeight: BodyWeightEntry,
    val isBodyWeightOutdated: Boolean,
)
