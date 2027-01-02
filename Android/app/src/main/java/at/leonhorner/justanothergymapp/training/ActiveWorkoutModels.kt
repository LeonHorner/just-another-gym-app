@file:UseSerializers(UuidSerializer::class, InstantIso8601Serializer::class)

package at.leonhorner.justanothergymapp.training

import at.leonhorner.justanothergymapp.core.model.InstantIso8601Serializer
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.SupersetMember
import at.leonhorner.justanothergymapp.core.model.UuidSerializer
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.core.progression.ProgressionRationale
import at.leonhorner.justanothergymapp.core.progression.SetTarget
import java.time.Instant
import java.util.UUID
import kotlinx.serialization.Serializable
import kotlinx.serialization.UseSerializers

/** Values of an open set before an earlier set with too few reps lowered them. */
@Serializable
data class WeightBeforeReduction(
    val weight: Double?,
    val suggestedWeight: Double?,
    /** Missing in drafts of older app versions, like [suggestedReps]. */
    val reps: Int? = null,
    val suggestedReps: Int? = null,
)

@Serializable
data class ActiveSetRow(
    val id: UUID = UUID.randomUUID(),
    val type: SetType,
    val weight: Double? = null,
    val reps: Int? = null,
    val rir: Int? = null,
    val suggestedWeight: Double? = null,
    val suggestedReps: Int? = null,
    /**
     * Weight carried over from the last logged set because no suggestion exists (first time with
     * this variant).
     */
    val prefilledWeight: Double? = null,
    /**
     * Set while the weight is lowered by an earlier set, so that correcting that set brings it
     * back.
     */
    val beforeReduction: WeightBeforeReduction? = null,
    val isCompleted: Boolean = false,
    /** True for a warm-up set of the plan, which follows a changed exercise. */
    val isPlannedWarmUp: Boolean = false,
) {
    private val hasOwnWeight: Boolean
        get() = weight != null && weight != suggestedWeight && weight != prefilledWeight

    private val hasOwnReps: Boolean
        get() = reps != null && reps != suggestedReps

    /**
     * Takes over a lowered [target] and remembers the planned values. Values the user entered stay.
     * They are not remembered, because an entry of the lowered value later replaces them.
     */
    fun reducedTo(target: SetTarget): ActiveSetRow =
        copy(
            weight = if (hasOwnWeight) weight else target.weight,
            reps = if (hasOwnReps) reps else target.reps,
            suggestedWeight = target.weight,
            suggestedReps = target.reps,
            beforeReduction =
                WeightBeforeReduction(
                    weight = if (hasOwnWeight) suggestedWeight else weight,
                    suggestedWeight = suggestedWeight,
                    reps = if (hasOwnReps) suggestedReps else reps,
                    suggestedReps = suggestedReps,
                ),
        )

    /** Brings back the values from before the reduction, except for values the user entered. */
    fun withoutReduction(): ActiveSetRow {
        val former = beforeReduction ?: return this
        val restoresReps = former.suggestedReps != null
        return copy(
            weight = if (hasOwnWeight) weight else former.weight,
            suggestedWeight = former.suggestedWeight,
            reps = if (hasOwnReps || !restoresReps) reps else former.reps,
            suggestedReps = former.suggestedReps ?: suggestedReps,
            beforeReduction = null,
        )
    }
}

@Serializable
data class ActiveExerciseItem(
    val id: UUID = UUID.randomUUID(),
    val exerciseId: UUID,
    val variantId: UUID? = null,
    val repRange: RepRange,
    val plannedSets: Int,
    val restSeconds: Int,
    /**
     * The rest of the plan, or the one set during this workout. Null if [restSeconds] came from the
     * exercise, and in drafts of older app versions.
     */
    val restOverride: Int? = null,
    override val supersetGroup: Int? = null,
    val note: String = "",
    val isSkipped: Boolean = false,
    val isPlanned: Boolean = true,
    /**
     * Position in the plan day as the workout started; null for added exercises and drafts of older
     * app versions.
     */
    val planIndex: Int? = null,
    val rationale: ProgressionRationale = ProgressionRationale.NoHistory,
    /** Set while an earlier set with too few reps lowers the open sets. */
    val rationaleBeforeReduction: ProgressionRationale? = null,
    val isStagnating: Boolean = false,
    val resetWeight: Double? = null,
    /** Repetitions per working set for a reset at the same weight, instead of [resetWeight]. */
    val resetReps: List<Int>? = null,
    val sets: List<ActiveSetRow> = emptyList(),
    val previousSets: List<WorkoutSet> = emptyList(),
) : SupersetMember<ActiveExerciseItem> {
    val suggestsReset: Boolean
        get() = resetWeight != null || resetReps != null

    /** The weight of the first working set. */
    val workingWeight: Double?
        get() = sets.firstOrNull { it.type == SetType.working }?.weight

    /** Weeks since the exercise was last done, if long enough to pause the progression. */
    val breakWeeks: Int?
        get() = ((rationaleBeforeReduction ?: rationale) as? ProgressionRationale.AfterBreak)?.weeks

    /** A lighter start after a break that was neither applied nor declined yet. */
    val hasOpenBreakWeight: Boolean
        get() = breakWeeks != null && resetWeight != null

    val hasLoggedSets: Boolean
        get() = sets.any { it.isCompleted }

    /** Planned warm-up sets that were neither logged nor deleted. */
    val openPlannedWarmUpCount: Int
        get() = sets.count { it.isPlannedWarmUp && !it.isCompleted }

    val nextUnloggedSetIndex: Int?
        get() = sets.indexOfFirst { !it.isCompleted }.takeIf { it >= 0 }

    /** Without the working set at [index] fewer sets are planned, also after a variant change. */
    fun removingSet(index: Int): ActiveExerciseItem =
        copy(
            sets = sets.filterIndexed { i, _ -> i != index },
            plannedSets = plannedSets - plannedCount(sets[index]),
        )

    /** Reverses [removingSet]. */
    fun insertingSet(row: ActiveSetRow, index: Int): ActiveExerciseItem =
        copy(
            sets = sets.toMutableList().apply { add(index, row) },
            plannedSets = plannedSets + plannedCount(row),
        )

    private fun plannedCount(row: ActiveSetRow) = if (row.type == SetType.working) 1 else 0

    val lastOpenWorkingSetIndex: Int?
        get() =
            sets.indexOfLast { it.type == SetType.working && !it.isCompleted }.takeIf { it >= 0 }

    override fun withSupersetGroup(group: Int?) = copy(supersetGroup = group)
}

@Serializable
data class RestTimerContext(
    val exerciseName: String,
    val setLabel: String,
    val targetSummary: String,
)

@Serializable
sealed class RestTimerState {
    @Serializable data object Idle : RestTimerState()

    @Serializable
    data class Running(
        val context: RestTimerContext,
        val endTime: Instant,
        val totalSeconds: Int,
    ) : RestTimerState()

    @Serializable data class Finished(val context: RestTimerContext) : RestTimerState()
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
    /** Missing in drafts of older app versions. */
    val continuedExerciseId: UUID? = null,
    /** The planned single workout; null for other workouts and in drafts of older versions. */
    val plannedWorkoutId: UUID? = null,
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
    /**
     * Suggested values, for example "80 kg × 8". Only set when they differ from what checking off
     * would log.
     */
    val suggestionSummary: String? = null,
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
