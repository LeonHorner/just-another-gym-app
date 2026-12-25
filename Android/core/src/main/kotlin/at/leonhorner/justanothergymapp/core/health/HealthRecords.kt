package at.leonhorner.justanothergymapp.core.health

import at.leonhorner.justanothergymapp.core.model.BodyWeightEntry
import at.leonhorner.justanothergymapp.core.model.BodyWeightLog
import at.leonhorner.justanothergymapp.core.model.BodyWeightSource
import at.leonhorner.justanothergymapp.core.model.WorkoutEnergyEstimator
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import java.time.Duration
import java.time.Instant
import java.util.UUID
import kotlin.math.abs

/** A completed workout as it is written to Apple Health or Health Connect. */
data class HealthWorkout(
    /**
     * Stays the same for every write of a workout, so the health store replaces it instead of
     * adding a second one.
     */
    val recordId: String,
    val title: String,
    val start: Instant,
    val end: Instant,
    /**
     * Estimated, never measured. `null` without a body weight or when the user did not turn it on.
     */
    val activeKilocalories: Int?,
) {
    companion object {
        /** `null` for a session without a duration, because its end is unknown. */
        fun from(
            session: WorkoutSession,
            title: String,
            estimatesCalories: Boolean,
            bodyWeights: List<BodyWeightEntry>,
        ): HealthWorkout? {
            val duration = session.durationSeconds?.takeIf { it > 0 } ?: return null
            val end = session.startedAt.plusSeconds(duration.toLong())
            return HealthWorkout(
                recordId = HealthRecordId.workout(session.id),
                title = title,
                start = session.startedAt,
                end = end,
                activeKilocalories =
                    if (estimatesCalories) {
                        WorkoutEnergyEstimator.activeKilocalories(
                            duration,
                            BodyWeightLog.entryForWorkout(end, bodyWeights)?.weight,
                        )
                    } else {
                        null
                    },
            )
        }
    }
}

/** Ids that the app gives its own records in Apple Health and Health Connect. */
object HealthRecordId {
    private const val WORKOUT_PREFIX = "justanothergymapp.workout."
    private const val BODY_WEIGHT_PREFIX = "justanothergymapp.weight."

    fun workout(sessionId: UUID): String = WORKOUT_PREFIX + sessionId

    fun bodyWeight(entryId: UUID): String = BODY_WEIGHT_PREFIX + entryId

    /** The entry a body weight record was written for, or `null` for a record of another app. */
    fun bodyWeightEntryId(recordId: String?): UUID? {
        if (recordId == null || !recordId.startsWith(BODY_WEIGHT_PREFIX)) return null
        return runCatching { UUID.fromString(recordId.removePrefix(BODY_WEIGHT_PREFIX)) }
            .getOrNull()
    }
}

/** A body weight read from Apple Health or Health Connect. */
data class HealthBodyWeight(
    /** Id that the health store gave the record. */
    val id: UUID,
    /** Id that the writing app gave the record. */
    val recordId: String? = null,
    val measuredAt: Instant,
    /** Body weight in kilograms. */
    val weight: Double,
)

object HealthBodyWeightImport {
    /**
     * Records this close together with the same weight are one measurement that several apps wrote.
     */
    private val DUPLICATE_INTERVAL = Duration.ofSeconds(60)
    private const val DUPLICATE_WEIGHT = 0.05

    /**
     * Entries to add or to replace by id. Missing records never remove an entry, because a health
     * store also returns nothing when reading is not allowed. [ignoredIds] are entries that the
     * user deleted or replaced in the app.
     */
    fun changes(
        records: List<HealthBodyWeight>,
        existing: List<BodyWeightEntry>,
        ignoredIds: Set<UUID>,
    ): List<BodyWeightEntry> {
        val entries = existing.associateBy { it.id }.toMutableMap()
        val changes = mutableListOf<BodyWeightEntry>()
        for (record in records.sortedBy { it.measuredAt }) {
            val ownId = HealthRecordId.bodyWeightEntryId(record.recordId)
            val entry =
                BodyWeightEntry(
                    id = ownId ?: record.id,
                    measuredAt = record.measuredAt,
                    weight = record.weight,
                    source = if (ownId == null) BodyWeightSource.health else null,
                )
            if (!BodyWeightEntry.isValid(entry.weight) || entry.id in ignoredIds) continue
            val known = entries[entry.id]
            if (known != null) {
                // The app is the source of its own entries; records of other apps can change.
                if (ownId != null || known == entry) continue
            } else if (entries.values.any { isSameMeasurement(it, entry) }) {
                continue
            }
            entries[entry.id] = entry
            changes += entry
        }
        return changes
    }

    private fun isSameMeasurement(first: BodyWeightEntry, second: BodyWeightEntry): Boolean =
        Duration.between(first.measuredAt, second.measuredAt).abs() <= DUPLICATE_INTERVAL &&
            abs(first.weight - second.weight) < DUPLICATE_WEIGHT
}
