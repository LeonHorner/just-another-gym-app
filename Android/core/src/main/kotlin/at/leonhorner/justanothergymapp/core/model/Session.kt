@file:UseSerializers(UuidSerializer::class, InstantIso8601Serializer::class)

package at.leonhorner.justanothergymapp.core.model

import java.time.Instant
import java.util.UUID
import kotlinx.serialization.Serializable
import kotlinx.serialization.UseSerializers

/** Distinguishes warm-up sets (excluded from progression and statistics) from working sets. */
@Serializable
enum class SetType(val rawValue: String) {
    warmUp("warmUp"),
    working("working"),
}

/** A single logged or planned set within a session exercise. */
@Serializable
data class WorkoutSet(
    val type: SetType,
    val weight: Double? = null,
    val reps: Int? = null,
    val distanceMeters: Double? = null,
    val durationSeconds: Int? = null,
    val rir: Int? = null,
)

/** Execution of one exercise variant inside a workout session. */
@Serializable
data class SessionExercise(
    val variantId: UUID,
    /**
     * Optional session-level superset group (allows ad-hoc pairing/splitting without changing the
     * plan).
     */
    val supersetGroup: Int? = null,
    val note: String? = null,
    val sets: List<WorkoutSet> = emptyList(),
)

/** A recorded workout session. `planVersionId` and `trainingDayId` are `null` for free workouts. */
@Serializable
data class WorkoutSession(
    val id: UUID = UUID.randomUUID(),
    val planVersionId: UUID? = null,
    val trainingDayId: UUID? = null,
    val gymId: UUID? = null,
    /** Name of the planned single workout the session was started from, as it was called then. */
    val name: String? = null,
    val startedAt: Instant,
    val durationSeconds: Int? = null,
    val exercises: List<SessionExercise> = emptyList(),
) {
    /** True when the session was logged without a day of a plan, freely or planned on its own. */
    val isFreeWorkout: Boolean
        get() = planVersionId == null && trainingDayId == null
}

/** Platform-neutral snapshot of all user training data. All weights are in kilograms. */
data class GymDataSnapshot(
    /** Default unit for workouts without a gym, for statistics and for gyms without an own unit. */
    val weightUnit: WeightUnit = WeightUnit.kg,
    val gyms: List<Gym> = emptyList(),
    val exercises: List<Exercise> = emptyList(),
    val variants: List<Variant> = emptyList(),
    val plans: List<Plan> = emptyList(),
    val sessions: List<WorkoutSession> = emptyList(),
    val bodyWeights: List<BodyWeightEntry> = emptyList(),
    val plannedWorkouts: List<PlannedWorkout> = emptyList(),
) {
    /** Gyms that are offered for a new workout. */
    val activeGyms: List<Gym>
        get() = gyms.filterNot { it.isInactive }

    /**
     * The same data with the first entry of every id. Only a damaged or handmade file repeats an
     * id, and a second object under the same id would break lookups by id.
     */
    fun keepingFirstEntryOfEachId(): GymDataSnapshot =
        copy(
            gyms = gyms.distinctBy { it.id },
            exercises = exercises.distinctBy { it.id },
            variants = variants.distinctBy { it.id },
            plans = plans.distinctBy { it.id },
            sessions = sessions.distinctBy { it.id },
            bodyWeights = bodyWeights.distinctBy { it.id },
            plannedWorkouts = plannedWorkouts.distinctBy { it.id },
        )
}

/**
 * Working sets per session with [variantId], oldest first, as the previous sets and the basis of
 * suggestions. Only sessions of [trainingDayId] count, because the exercises done before make days
 * hard to compare. Without one on that day, or without a day, all sessions count.
 */
fun List<WorkoutSession>.workingSetHistory(
    variantId: UUID,
    trainingDayId: UUID?,
): List<List<WorkoutSet>> {
    val uses = mapNotNull { session ->
        val sets =
            session.exercises
                .filter { it.variantId == variantId }
                .flatMap { it.sets }
                .filter { it.type == SetType.working }
        if (sets.isEmpty()) null else session to sets
    }
    val sameDay = uses.filter { (session, _) ->
        trainingDayId != null && session.trainingDayId == trainingDayId
    }
    return sameDay
        .ifEmpty { uses }
        .sortedBy { (session, _) -> session.startedAt }
        .map { (_, sets) -> sets }
}
