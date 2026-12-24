@file:UseSerializers(UuidSerializer::class)

package at.leonhorner.justanothergymapp.core.health

import at.leonhorner.justanothergymapp.core.model.UuidSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.UseSerializers
import java.util.UUID

/**
 * Keeps track of what still has to be written to or deleted from Apple Health or Health Connect, so a failed
 * write can be repeated and never blocks saving in the app.
 */
@Serializable
data class HealthOutbox(
    val workouts: Queue = Queue(),
    val bodyWeights: Queue = Queue(),
    /** Body weights that the user deleted or replaced in the app. They are not read again. */
    val ignoredBodyWeightIds: Set<UUID> = emptySet(),
) {
    /** Items of one kind, by the id they have in the app. */
    @Serializable
    data class Queue(
        val toWrite: Set<UUID> = emptySet(),
        val toDelete: Set<UUID> = emptySet(),
        val written: Set<UUID> = emptySet(),
    ) {
        /**
         * New items are written. Changed ones only if they were written before, so that nothing older than the
         * user's opt-in is added.
         */
        fun saved(id: UUID, isNew: Boolean): Queue =
            if (isNew || id in written) copy(toWrite = toWrite + id, toDelete = toDelete - id) else this

        fun deleted(id: UUID): Queue =
            copy(toWrite = toWrite - id, toDelete = if (id in written) toDelete + id else toDelete)

        /** Drops an item that cannot be written, for example because it no longer exists. */
        fun skipping(id: UUID): Queue = copy(toWrite = toWrite - id)

        fun finishedWriting(id: UUID): Queue = copy(toWrite = toWrite - id, written = written + id)

        fun finishedDeleting(id: UUID): Queue = copy(toDelete = toDelete - id, written = written - id)

        /** Remembers an item that is known to be in the health store, for example after a new installation. */
        fun found(id: UUID): Queue = copy(written = written + id)

        /** Removes everything that was written before. */
        fun deletingAll(): Queue = copy(toWrite = emptySet(), toDelete = written)

        /** Forgets open work after the user turned writing off. */
        fun withoutOpenWork(): Queue = copy(toWrite = emptySet(), toDelete = emptySet())
    }
}
