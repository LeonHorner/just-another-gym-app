package at.leonhorner.justanothergymapp.health

import at.leonhorner.justanothergymapp.core.health.HealthBodyWeight
import at.leonhorner.justanothergymapp.core.health.HealthWorkout
import at.leonhorner.justanothergymapp.core.model.BodyWeightEntry
import java.time.Instant
import java.util.UUID

/** Parts of the health integration that the user turns on one by one. */
enum class HealthFeature {
    WORKOUTS,
    CALORIES,
    WRITE_BODY_WEIGHT,
    READ_BODY_WEIGHT,
}

enum class HealthAvailability {
    AVAILABLE,
    NEEDS_INSTALL,
    UNSUPPORTED,
}

/** Access to the health store of the device. Every suspending function throws when it fails. */
interface HealthClient {
    fun availability(): HealthAvailability

    suspend fun allowedFeatures(): Set<HealthFeature>

    /** Adds the workout or replaces the one with the same record id. */
    suspend fun write(workout: HealthWorkout)

    suspend fun deleteWorkout(sessionId: UUID)

    /** Adds the entry or replaces the one written for it before. */
    suspend fun write(entry: BodyWeightEntry)

    suspend fun deleteBodyWeight(entryId: UUID)

    suspend fun bodyWeights(since: Instant): List<HealthBodyWeight>
}
