@file:UseSerializers(UuidSerializer::class)

package at.leonhorner.justanothergymapp.core.health

import at.leonhorner.justanothergymapp.core.model.UuidSerializer
import java.util.UUID
import kotlinx.serialization.Serializable
import kotlinx.serialization.UseSerializers

/**
 * Keeps track of what still has to be written to or deleted from Apple Health or Health Connect, so
 * a failed write can be repeated and never blocks saving in the app.
 */
@Serializable
data class HealthOutbox(
    val workouts: Queue = Queue(),
    val bodyWeights: Queue = Queue(),
    /** Body weights that the user deleted or replaced in the app. They are not read again. */
    val ignoredBodyWeightIds: Set<UUID> = emptySet(),
    /**
     * Workouts that were written together with an estimate of their calories. Version 1.1.0-beta.2
     * did not remember it, so every workout may have calories when nothing is stored.
     */
    val workoutsWithCalories: Set<UUID> = workouts.written,
) {
    fun finishedWritingWorkout(id: UUID, withCalories: Boolean): HealthOutbox =
        copy(
            workouts = workouts.finishedWriting(id),
            workoutsWithCalories =
                if (withCalories) workoutsWithCalories + id else workoutsWithCalories - id,
        )

    fun finishedDeletingWorkout(id: UUID): HealthOutbox =
        copy(
            workouts = workouts.finishedDeleting(id),
            workoutsWithCalories = workoutsWithCalories - id,
        )

    /** Writes the workouts again that have calories, so that the new records come without them. */
    fun rewritingWorkoutsWithCalories(): HealthOutbox =
        copy(
            workouts =
                (workoutsWithCalories - workouts.toDelete).fold(workouts) { queue, id ->
                    queue.saved(id, isNew = false)
                }
        )

    /** Items of one kind, by the id they have in the app. */
    @Serializable
    data class Queue(
        val toWrite: Set<UUID> = emptySet(),
        val toDelete: Set<UUID> = emptySet(),
        val written: Set<UUID> = emptySet(),
    ) {
        /**
         * New items are written. Changed ones only if they were written before, so that nothing
         * older than the user's opt-in is added.
         */
        fun saved(id: UUID, isNew: Boolean): Queue =
            if (isNew || id in written) copy(toWrite = toWrite + id, toDelete = toDelete - id)
            else this

        fun deleted(id: UUID): Queue =
            copy(toWrite = toWrite - id, toDelete = if (id in written) toDelete + id else toDelete)

        /** Drops an item that cannot be written, for example because it no longer exists. */
        fun skipping(id: UUID): Queue = copy(toWrite = toWrite - id)

        fun finishedWriting(id: UUID): Queue = copy(toWrite = toWrite - id, written = written + id)

        fun finishedDeleting(id: UUID): Queue =
            copy(toDelete = toDelete - id, written = written - id)

        /**
         * Remembers an item that is known to be in the health store, for example after a new
         * installation.
         */
        fun found(id: UUID): Queue = copy(written = written + id)

        /**
         * Removes everything that was written before. A write that is running right now can still
         * finish, so open ones are included.
         */
        fun deletingAll(): Queue = copy(toWrite = emptySet(), toDelete = written + toWrite)

        /** Whether something is in the health store that the user has not deleted yet. */
        val hasRecords: Boolean
            get() = (written - toDelete).isNotEmpty()

        /** Forgets open work after the user turned writing off. */
        fun withoutOpenWork(): Queue = copy(toWrite = emptySet(), toDelete = emptySet())
    }
}
