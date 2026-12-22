@file:UseSerializers(UuidSerializer::class, InstantIso8601Serializer::class)

package at.leonhorner.justanothergymapp.training

import at.leonhorner.justanothergymapp.core.model.InstantIso8601Serializer
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.UuidSerializer
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.core.progression.ProgressionRationale
import java.time.Instant
import java.util.UUID
import kotlinx.serialization.Serializable
import kotlinx.serialization.UseSerializers

@Serializable
data class ActiveSetRow(
    val id: UUID = UUID.randomUUID(),
    val type: SetType,
    val weight: Double? = null,
    val reps: Int? = null,
    val rir: Int? = null,
    val suggestedWeight: Double? = null,
    val suggestedReps: Int? = null,
    /** Weight carried over from the last logged set because no suggestion exists (first time with this variant). */
    val prefilledWeight: Double? = null,
    val isCompleted: Boolean = false,
)

@Serializable
data class ActiveExerciseItem(
    val id: UUID = UUID.randomUUID(),
    val exerciseId: UUID,
    val variantId: UUID? = null,
    val repRange: RepRange,
    val plannedSets: Int,
    val restSeconds: Int,
    val supersetGroup: Int? = null,
    val note: String = "",
    val isSkipped: Boolean = false,
    val isPlanned: Boolean = true,
    val rationale: ProgressionRationale = ProgressionRationale.NoHistory,
    val isStagnating: Boolean = false,
    val resetWeight: Double? = null,
    val sets: List<ActiveSetRow> = emptyList(),
    val previousSets: List<WorkoutSet> = emptyList(),
)

@Serializable
data class RestTimerContext(
    val exerciseName: String,
    val setLabel: String,
    val targetSummary: String,
)

@Serializable
sealed class RestTimerState {
    @Serializable
    data object Idle : RestTimerState()

    @Serializable
    data class Running(
        val context: RestTimerContext,
        val endTime: Instant,
        val totalSeconds: Int,
    ) : RestTimerState()

    @Serializable
    data class Finished(
        val context: RestTimerContext,
    ) : RestTimerState()
}

@Serializable
data class ActiveWorkoutDraft(
    val version: Int = CURRENT_VERSION,
    val sessionId: UUID,
    val title: String,
    val planVersionId: UUID? = null,
    val trainingDayId: UUID? = null,
    val gymId: UUID? = null,
    val startedAt: Instant,
    val selectedExerciseIndex: Int = 0,
    val exercises: List<ActiveExerciseItem> = emptyList(),
    val restTimerState: RestTimerState = RestTimerState.Idle,
) {
    companion object {
        const val CURRENT_VERSION = 1
    }
}

data class CompletedSetRestEvent(
    val exerciseName: String,
    val nextSetLabel: String,
    val targetSummary: String,
    val restSeconds: Int,
    val suppressRest: Boolean,
)

data class WorkoutNotificationSnapshot(
    /** Exercise with its variant, for example "Row · Cable". */
    val exerciseName: String,
    val setLabel: String,
    val targetSummary: String,
    val completedSets: Int,
    val totalSets: Int,
    val canCheckOff: Boolean,
    val isWorkoutComplete: Boolean,
)

/** Snapshot for one-tap undo after deleting a set. */
data class DeletedSetUndo(
    val exerciseItemId: UUID,
    val setIndex: Int,
    val row: ActiveSetRow,
)

/** Snapshot for one-tap undo after removing an exercise from the running workout. */
data class RemovedExerciseUndo(
    val index: Int,
    val item: ActiveExerciseItem,
    /** Superset partner that was left alone and therefore lost its group. */
    val unlinkedPartnerId: UUID?,
)
