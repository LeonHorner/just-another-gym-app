@file:UseSerializers(UuidSerializer::class, InstantIso8601Serializer::class)

package at.leonhorner.justanothergymapp.core.model

import kotlinx.serialization.Serializable
import kotlinx.serialization.UseSerializers
import java.time.Instant
import java.util.UUID
import kotlin.math.max

/** Inclusive target repetition range for double progression. */
@Serializable
data class RepRange(
    val min: Int,
    val max: Int,
) {
    init {
        require(min >= 1) { "RepRange.min must be at least 1" }
        require(max >= min) { "RepRange.max must be greater than or equal to min" }
    }

    companion object {
        val STRENGTH = RepRange(min = 6, max = 10)
        val HYPERTROPHY = RepRange(min = 8, max = 12)
        val ENDURANCE = RepRange(min = 10, max = 15)

        /** Standard presets offered when creating or editing a plan exercise. */
        val presets: List<RepRange> = listOf(STRENGTH, HYPERTROPHY, ENDURANCE)

        /** Maps a single target rep count to the closest preset range (used by CSV import). */
        fun preset(forTargetReps: Int): RepRange = when {
            forTargetReps <= 8 -> STRENGTH
            forTargetReps in 9..10 -> HYPERTROPHY
            forTargetReps in 11..12 -> ENDURANCE
            else -> RepRange(min = max(1, forTargetReps - 2), max = forTargetReps + 2)
        }
    }
}

/** One exercise entry inside a training day of a plan version. */
@Serializable
data class PlanExercise(
    val exerciseId: UUID,
    val sets: Int,
    val repRange: RepRange,
    val restSeconds: Int? = null,
    val supersetGroup: Int? = null,
    val note: String? = null,
)

/** A named day in a rotating training plan (e.g., Push, Legs, Pull). */
@Serializable
data class TrainingDay(
    val id: UUID = UUID.randomUUID(),
    val name: String,
    val exercises: List<PlanExercise> = emptyList(),
)

/** Immutable snapshot of a plan at a given point in time. */
@Serializable
data class PlanVersion(
    val id: UUID = UUID.randomUUID(),
    val createdAt: Instant,
    val reason: String? = null,
    val days: List<TrainingDay> = emptyList(),
)

/** A versioned training plan containing ordered snapshots. */
@Serializable
data class Plan(
    val id: UUID = UUID.randomUUID(),
    val name: String,
    val versions: List<PlanVersion> = emptyList(),
) {
    /** Most recently created version of the plan. */
    val latestVersion: PlanVersion?
        get() = versions.maxByOrNull { it.createdAt } ?: versions.lastOrNull()
}

/** Computes the next training day in a weekday-independent rotating cycle. */
object PlanCycle {
    /**
     * Returns the day following the most recently completed session belonging to [planVersion]'s days.
     * Free workouts (`trainingDayId == null`) are ignored and do not advance the cycle.
     */
    fun nextTrainingDay(
        planVersion: PlanVersion,
        sessions: List<WorkoutSession>,
    ): TrainingDay? {
        if (planVersion.days.isEmpty()) return null
        val dayIDs = planVersion.days.map { it.id }.toSet()
        val lastPlanSession = sessions
            .filter { it.trainingDayId != null && dayIDs.contains(it.trainingDayId) }
            .maxByOrNull { it.startedAt }

        val lastDayId = lastPlanSession?.trainingDayId ?: return planVersion.days.first()
        val lastIndex = planVersion.days.indexOfFirst { it.id == lastDayId }
        if (lastIndex < 0) return planVersion.days.first()

        val nextIndex = (lastIndex + 1) % planVersion.days.size
        return planVersion.days[nextIndex]
    }
}
