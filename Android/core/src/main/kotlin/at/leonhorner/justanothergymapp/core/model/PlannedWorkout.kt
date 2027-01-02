@file:UseSerializers(
    UuidSerializer::class,
    InstantIso8601Serializer::class,
    LocalDateSerializer::class,
)

package at.leonhorner.justanothergymapp.core.model

import java.time.Instant
import java.time.LocalDate
import java.util.UUID
import kotlinx.serialization.Serializable
import kotlinx.serialization.UseSerializers

/** A single workout prepared in advance. It belongs to no plan and never changes a cycle. */
@Serializable
data class PlannedWorkout(
    val id: UUID = UUID.randomUUID(),
    val name: String,
    /** `null` for a workout that can be done at any time. */
    val day: LocalDate? = null,
    /** Gym the workout starts in. `null` takes the gym that is selected at the start. */
    val gymId: UUID? = null,
    val note: String? = null,
    val exercises: List<PlanExercise> = emptyList(),
    val createdAt: Instant,
    /** Set once the workout was done. */
    val completedAt: Instant? = null,
    /** The session it was done with. The session may have been deleted since. */
    val completedSessionId: UUID? = null,
) {
    val isCompleted: Boolean
        get() = completedAt != null

    /** Marks the workout as done with [session], at the time the session ended. */
    fun completedWith(session: WorkoutSession): PlannedWorkout =
        copy(
            completedAt = session.startedAt.plusSeconds((session.durationSeconds ?: 0).toLong()),
            completedSessionId = session.id,
        )

    /** The same workout to plan again, without a day and not done yet. */
    fun duplicated(createdAt: Instant, id: UUID = UUID.randomUUID()): PlannedWorkout =
        copy(
            id = id,
            day = null,
            createdAt = createdAt,
            completedAt = null,
            completedSessionId = null,
        )
}

/** Open workouts with a day, earliest first. */
val List<PlannedWorkout>.dated: List<PlannedWorkout>
    get() = filter {
        !it.isCompleted && it.day != null
    }
        .sortedWith(compareBy<PlannedWorkout> { it.day }.thenBy { it.createdAt })

/** Open workouts without a day, in the order they were created. */
val List<PlannedWorkout>.undated: List<PlannedWorkout>
    get() = filter { !it.isCompleted && it.day == null }.sortedBy { it.createdAt }

/** Done workouts, latest first. */
val List<PlannedWorkout>.completed: List<PlannedWorkout>
    get() = filter { it.isCompleted }.sortedByDescending { it.completedAt }

/**
 * Open workouts as the home screen offers them: from [today] on by day, then those without a day,
 * then those whose day has passed, latest first.
 */
fun List<PlannedWorkout>.upcoming(today: LocalDate): List<PlannedWorkout> {
    val (passed, ahead) = dated.partition { it.day != null && it.day < today }
    return ahead + undated + passed.reversed()
}
