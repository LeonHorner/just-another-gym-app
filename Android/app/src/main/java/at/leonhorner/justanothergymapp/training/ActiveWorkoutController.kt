package at.leonhorner.justanothergymapp.training

import at.leonhorner.justanothergymapp.core.model.PlannedWorkout
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.RestDuration
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.VariantResolver
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.WorkoutLayoutEntry
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.core.model.defaultRestSecondsOf
import at.leonhorner.justanothergymapp.core.model.gatheringSupersets
import at.leonhorner.justanothergymapp.core.model.linkingSuperset
import at.leonhorner.justanothergymapp.core.model.movingExercise
import at.leonhorner.justanothergymapp.core.model.restSecondsOf
import at.leonhorner.justanothergymapp.core.model.supersetLabels
import at.leonhorner.justanothergymapp.core.model.unlinkingSeparatedExercises
import at.leonhorner.justanothergymapp.core.model.weightUnitForGym
import at.leonhorner.justanothergymapp.core.model.workingSetHistory
import at.leonhorner.justanothergymapp.core.model.workoutExercises
import at.leonhorner.justanothergymapp.core.progression.ProgressionEngine
import at.leonhorner.justanothergymapp.core.progression.ProgressionRationale
import at.leonhorner.justanothergymapp.core.progression.SetTarget
import at.leonhorner.justanothergymapp.core.progression.trainingBreak
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import java.time.Duration
import java.time.Instant
import java.util.UUID
import kotlin.math.max
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

data class ActiveWorkoutState(
    val sessionId: UUID = UUID.randomUUID(),
    val title: String,
    val planVersionId: UUID? = null,
    val trainingDayId: UUID? = null,
    /** The planned single workout that is done once the session is saved. Its name is the title. */
    val plannedWorkoutId: UUID? = null,
    val gymId: UUID? = null,
    val startedAt: Instant,
    val exercises: List<ActiveExerciseItem> = emptyList(),
    val selectedExerciseIndex: Int = 0,
    /**
     * Exercise of the last logged set, or its superset partner whose turn it is. The notification
     * goes on from here, no matter which exercise is open in the app.
     */
    val continuedExerciseId: UUID? = null,
    val undoDeletedSet: DeletedSetUndo? = null,
    val undoRemovedExercise: RemovedExerciseUndo? = null,
    /**
     * Asks once at the start how to continue after a break. Not part of the draft, because every
     * exercise keeps its own suggestion.
     */
    val showsBreakNotice: Boolean = false,
    val stateRevision: Int = 0,
) {
    val isFreeWorkout: Boolean
        get() = planVersionId == null && trainingDayId == null

    val currentExercise: ActiveExerciseItem?
        get() = exercises.getOrNull(selectedExerciseIndex)

    val completedWorkingSetCount: Int
        get() = exercises.flatMap { it.sets }.count { it.type == SetType.working && it.isCompleted }

    /** Of a skipped exercise only the sets that were already logged count. */
    val totalWorkingSetCount: Int
        get() = exercises.sumOf { item ->
            item.sets.count { it.type == SetType.working && (it.isCompleted || !item.isSkipped) }
        }

    /** After the last open working set no rest is needed. */
    val hasOpenWorkingSet: Boolean
        get() = completedWorkingSetCount < totalWorkingSetCount

    val loggedSetCount: Int
        get() = exercises.sumOf { item -> item.sets.count { it.isCompleted } }

    val hasLoggedSet: Boolean
        get() = loggedSetCount > 0

    val allPlannedSetsCompleted: Boolean
        get() = totalWorkingSetCount > 0 && completedWorkingSetCount >= totalWorkingSetCount

    /**
     * Per UX decision, a completed plan workout cannot be discarded from the finish dialog. Sets
     * and exercises added during the workout make it incomplete again until they are logged.
     */
    val canDiscard: Boolean
        get() {
            val active = exercises.filter { !it.isSkipped }
            if (active.none { it.isPlanned }) return true
            return active.any { item ->
                val working = item.sets.filter { it.type == SetType.working }
                working.isEmpty() || working.any { !it.isCompleted }
            }
        }

    /**
     * The next exercise after [exerciseIndex], wrapping around, that still has a working set to
     * log.
     */
    fun nextOpenExerciseIndex(exerciseIndex: Int): Int? =
        (1 until exercises.size)
            .map { (exerciseIndex + it) % exercises.size }
            .firstOrNull { candidate ->
                val item = exercises[candidate]
                !item.isSkipped && item.sets.any { it.type == SetType.working && !it.isCompleted }
            }
}

/**
 * Pure Kotlin state controller for guided plan workouts and free workouts. Delegates all
 * progression math strictly to `core.progression.ProgressionEngine`.
 */
class ActiveWorkoutController(
    initialState: ActiveWorkoutState,
    val now: () -> Instant = { Instant.now() },
) {
    private val _state = MutableStateFlow(initialState)

    /** The planned single workout, which stays the same during the whole workout. */
    val plannedWorkoutId: UUID? = initialState.plannedWorkoutId
    val state: StateFlow<ActiveWorkoutState> = _state.asStateFlow()

    var onSetRestEvent: ((CompletedSetRestEvent) -> Unit)? = null

    /** Unit of the gym of this workout. */
    private fun weightUnit(store: GymStore): WeightUnit =
        store.state.value.snapshot.weightUnitForGym(_state.value.gymId)

    fun selectExercise(index: Int) {
        val current = _state.value
        if (index !in current.exercises.indices || index == current.selectedExerciseIndex) return
        _state.value =
            current.copy(selectedExerciseIndex = index, stateRevision = current.stateRevision + 1)
    }

    /**
     * The title of a free workout is stored when it starts, so it has to follow the app language.
     */
    fun applyLanguageChange(freeWorkoutTitle: String) {
        val current = _state.value
        if (current.isFreeWorkout && plannedWorkoutId == null) {
            _state.value = current.copy(title = freeWorkoutTitle)
        }
    }

    fun nextUnloggedSetIndex(exerciseIndex: Int): Int? =
        _state.value.exercises.getOrNull(exerciseIndex)?.nextUnloggedSetIndex

    fun nextOpenExerciseIndex(exerciseIndex: Int): Int? =
        _state.value.nextOpenExerciseIndex(exerciseIndex)

    /** A set belongs to a variant, so nothing can be logged before one is chosen. */
    fun isSetCheckOffEnabled(exerciseIndex: Int, setIndex: Int): Boolean {
        val ex = _state.value.exercises.getOrNull(exerciseIndex) ?: return false
        val row = ex.sets.getOrNull(setIndex) ?: return false
        if (row.isCompleted) return true
        return ex.variantId != null && nextUnloggedSetIndex(exerciseIndex) == setIndex
    }

    fun updateSet(
        exerciseIndex: Int,
        setIndex: Int,
        weight: Double?,
        reps: Int?,
        rir: Int?,
        confirmCheckOff: Boolean,
        store: GymStore,
    ) {
        val current = _state.value
        val item = current.exercises.getOrNull(exerciseIndex) ?: return
        val row = item.sets.getOrNull(setIndex) ?: return
        val canCheckOff =
            confirmCheckOff && !row.isCompleted && isSetCheckOffEnabled(exerciseIndex, setIndex)

        if (canCheckOff) dismissUndo()
        val updatedRow =
            row.copy(
                weight = weight,
                reps = reps,
                rir = rir,
                isCompleted = if (canCheckOff) true else row.isCompleted,
            )
        val updatedSets = item.sets.toMutableList().apply { this[setIndex] = updatedRow }
        val updatedItem = item.copy(sets = updatedSets)
        mutateExercise(exerciseIndex) { updatedItem }
        if (updatedRow.type == SetType.working) {
            recomputeRule4Reduction(exerciseIndex, store)
            carryLoggedWeightForward(exerciseIndex)
        }
        if (canCheckOff) handleSetLogged(exerciseIndex, updatedRow.type, store)
    }

    /** Weight a new entry is compared with to notice typing mistakes. */
    fun referenceWeight(exerciseIndex: Int, setIndex: Int): Double? {
        val item = _state.value.exercises.getOrNull(exerciseIndex) ?: return null
        return item.sets.getOrNull(setIndex)?.suggestedWeight
            ?: item.sets.lastOrNull { it.type == SetType.working && it.isCompleted }?.weight
            ?: item.previousSets.mapNotNull { it.weight }.maxOrNull()
    }

    /**
     * Changes target and rest for this session only. Open sets that were not edited get the new
     * suggestion.
     */
    fun updateTarget(exerciseIndex: Int, repRange: RepRange, restSeconds: Int, store: GymStore) {
        val item = _state.value.exercises.getOrNull(exerciseIndex) ?: return
        if (repRange != item.repRange) refillOpenSets(exerciseIndex, repRange, store)
        updateRest(exerciseIndex, restSeconds)
    }

    /**
     * Changes the rest of the exercise for this session only, from the next rest on. Plan and
     * exercise stay as they are.
     */
    fun updateRest(exerciseIndex: Int, seconds: Int) {
        val item = _state.value.exercises.getOrNull(exerciseIndex) ?: return
        if (item.restSeconds == seconds) return
        mutateExercise(exerciseIndex) { it.copy(restSeconds = seconds, restOverride = seconds) }
    }

    /**
     * Applies the setting for suggestions to the running workout. Open sets that were not edited
     * switch between the suggestion and the values of the last session.
     */
    fun applySuggestionSetting(store: GymStore) {
        _state.value.exercises.forEachIndexed { index, item ->
            refillOpenSets(index, item.repRange, store)
        }
    }

    private fun refillOpenSets(exerciseIndex: Int, repRange: RepRange, store: GymStore) {
        val item = _state.value.exercises.getOrNull(exerciseIndex) ?: return
        val snapshot = store.state.value.snapshot
        val variant = snapshot.variants.firstOrNull { it.id == item.variantId }
        val fresh = freshItem(item, variant, repRange, store)
        val lastSession =
            variant
                ?.let {
                    ProgressionEngine.repeatLastSession(
                        it,
                        item.sets.count { row -> row.type == SetType.working },
                        snapshot.sessions.workingSetHistory(it.id, _state.value.trainingDayId),
                        weightUnit(store),
                    )
                }
                .orEmpty()
        var workingIndex = -1
        val updatedSets =
            item.sets.map { row ->
                if (row.type != SetType.working) {
                    return@map if (store.state.value.suggestsWeights) row
                    else row.copy(suggestedWeight = null, suggestedReps = null)
                }
                workingIndex += 1
                if (row.isCompleted) return@map row
                val target = fresh.sets.getOrElse(workingIndex) { fresh.sets.last() }
                // Sets without suggested repetitions were filled without a suggestion.
                val last = lastSession.getOrNull(workingIndex)
                val filledWeight =
                    if (row.suggestedReps == null) last?.weight else row.suggestedWeight
                val filledReps = row.suggestedReps ?: last?.reps ?: item.repRange.min
                row.copy(
                    weight = if (row.weight == filledWeight) target.weight else row.weight,
                    reps = if (row.reps == filledReps) target.reps else row.reps,
                    suggestedWeight = target.suggestedWeight,
                    suggestedReps = target.suggestedReps,
                    beforeReduction = null,
                )
            }
        mutateExercise(exerciseIndex) {
            it.copy(
                repRange = repRange,
                sets = updatedSets,
                rationale = fresh.rationale,
                rationaleBeforeReduction = null,
                isStagnating = fresh.isStagnating,
                resetWeight = fresh.resetWeight,
                resetReps = fresh.resetReps,
            )
        }
        recomputeRule4Reduction(exerciseIndex, store)
    }

    /** The exercise as it would start now, with [variant] and [repRange]. */
    private fun freshItem(
        item: ActiveExerciseItem,
        variant: Variant?,
        repRange: RepRange,
        store: GymStore,
    ): ActiveExerciseItem =
        buildExerciseItem(
            exerciseId = item.exerciseId,
            variant = variant,
            setsCount = item.plannedSets,
            repRange = repRange,
            restSeconds = item.restSeconds,
            supersetGroup = item.supersetGroup,
            note = item.note,
            isPlanned = item.isPlanned,
            gymId = _state.value.gymId,
            trainingDayId = _state.value.trainingDayId,
            store = store,
        )

    fun toggleCheckOff(exerciseIndex: Int, setIndex: Int, store: GymStore) {
        val current = _state.value
        val item = current.exercises.getOrNull(exerciseIndex) ?: return
        val row = item.sets.getOrNull(setIndex) ?: return

        if (row.isCompleted) {
            val updatedSets =
                item.sets.toMutableList().apply { this[setIndex] = row.copy(isCompleted = false) }
            mutateExercise(exerciseIndex) { item.copy(sets = updatedSets) }
            if (row.type == SetType.working) recomputeRule4Reduction(exerciseIndex, store)
            return
        }

        if (!isSetCheckOffEnabled(exerciseIndex, setIndex)) return
        val variant =
            item.variantId?.let { vid ->
                store.state.value.snapshot.variants.firstOrNull { it.id == vid }
            }
        val effectiveWeight =
            if (variant?.weightKind == WeightKind.bodyweight) null
            else (row.weight ?: row.suggestedWeight)
        val effectiveReps = row.reps ?: row.suggestedReps ?: item.repRange.min

        val updatedSets =
            item.sets.toMutableList().apply {
                this[setIndex] =
                    row.copy(weight = effectiveWeight, reps = effectiveReps, isCompleted = true)
            }
        dismissUndo()
        mutateExercise(exerciseIndex) { item.copy(sets = updatedSets) }

        if (row.type == SetType.working) {
            recomputeRule4Reduction(exerciseIndex, store)
            carryLoggedWeightForward(exerciseIndex)
        }
        handleSetLogged(exerciseIndex, row.type, store)
    }

    fun addWarmUpSet(exerciseIndex: Int, store: GymStore) =
        mutateExercise(exerciseIndex) {
            it.addingWarmUpSets(1, isPlanned = false, gymId = _state.value.gymId, store = store)
        }

    /**
     * Adds a working set with the values of the last one. With suggestions it aims for at least the
     * lower end of the target range and follows a reduction.
     */
    fun addWorkingSet(exerciseIndex: Int, store: GymStore) {
        val item = _state.value.exercises.getOrNull(exerciseIndex) ?: return
        val lastWorking = item.sets.lastOrNull { it.type == SetType.working }
        // A weight taken over from the last session stays when an earlier set is logged with
        // another
        // one.
        val followsLoggedWeight =
            lastWorking?.suggestedWeight == null &&
                (item.previousSets.isEmpty() || lastWorking?.prefilledWeight != null)
        // An own weight that was already logged is the plan for the new set, so a reduction applies
        // to it.
        val repeatsOwnWeight =
            lastWorking?.isCompleted == true &&
                lastWorking.suggestedWeight != null &&
                lastWorking.weight != lastWorking.suggestedWeight
        val lowestReps = if (store.state.value.suggestsWeights) item.repRange.min else 0
        val lastReps = lastWorking?.reps ?: lastWorking?.suggestedReps ?: item.repRange.min
        val newRow =
            ActiveSetRow(
                type = SetType.working,
                weight = lastWorking?.weight ?: lastWorking?.suggestedWeight,
                reps = max(lastReps, lowestReps),
                suggestedWeight =
                    if (repeatsOwnWeight) lastWorking.weight else lastWorking?.suggestedWeight,
                suggestedReps = lastWorking?.suggestedReps?.let { max(it, lowestReps) },
                prefilledWeight = lastWorking?.weight?.takeIf { followsLoggedWeight },
                beforeReduction = lastWorking?.beforeReduction.takeUnless { repeatsOwnWeight },
            )
        mutateExercise(exerciseIndex) {
            it.copy(sets = it.sets + newRow, plannedSets = it.plannedSets + 1)
        }
        recomputeRule4Reduction(exerciseIndex, store)
    }

    private fun weightKind(item: ActiveExerciseItem, store: GymStore): WeightKind =
        store.state.value.snapshot.variants.firstOrNull { it.id == item.variantId }?.weightKind
            ?: WeightKind.absolute

    fun deleteSet(exerciseIndex: Int, setIndex: Int, store: GymStore) {
        val current = _state.value
        val item = current.exercises.getOrNull(exerciseIndex) ?: return
        val removed = item.sets.getOrNull(setIndex) ?: return
        val updatedExercises =
            current.exercises.toMutableList().apply {
                this[exerciseIndex] = item.removingSet(setIndex)
            }
        _state.value =
            current.copy(
                exercises = updatedExercises,
                undoDeletedSet = DeletedSetUndo(item.id, setIndex, removed),
                undoRemovedExercise = null,
                stateRevision = current.stateRevision + 1,
            )
        recomputeRule4Reduction(exerciseIndex, store)
    }

    /** Takes the last open working set away. Logged sets and warm-ups stay. */
    fun deleteLastOpenWorkingSet(exerciseIndex: Int, store: GymStore) {
        val item = _state.value.exercises.getOrNull(exerciseIndex) ?: return
        item.lastOpenWorkingSetIndex?.let { deleteSet(exerciseIndex, it, store) }
    }

    fun restoreDeletedSet(store: GymStore) {
        val current = _state.value
        val undo = current.undoDeletedSet ?: return
        val exerciseIndex = current.exercises.indexOfFirst { it.id == undo.exerciseItemId }
        val item = current.exercises.getOrNull(exerciseIndex) ?: return
        val targetIndex = undo.setIndex.coerceIn(0, item.sets.size)
        val updatedExercises =
            current.exercises.toMutableList().apply {
                this[exerciseIndex] = item.insertingSet(undo.row, targetIndex)
            }
        _state.value =
            current.copy(
                exercises = updatedExercises,
                undoDeletedSet = null,
                stateRevision = current.stateRevision + 1,
            )
        recomputeRule4Reduction(exerciseIndex, store)
    }

    fun dismissUndo() {
        val current = _state.value
        if (current.undoDeletedSet != null || current.undoRemovedExercise != null) {
            _state.value = current.copy(undoDeletedSet = null, undoRemovedExercise = null)
        }
    }

    /**
     * Removes an exercise with its logged sets from the session only. [restoreRemovedExercise]
     * brings it back.
     */
    fun removeExercise(index: Int) {
        val current = _state.value
        val removed = current.exercises.getOrNull(index) ?: return
        val remaining = current.exercises.toMutableList().apply { removeAt(index) }

        val partners =
            removed.supersetGroup?.let { group ->
                remaining.indices.filter { remaining[it].supersetGroup == group }
            }
        val unlinked = partners?.singleOrNull()
        if (unlinked != null) remaining[unlinked] = remaining[unlinked].copy(supersetGroup = null)

        // If the selected exercise is gone, focus the one that moved into its place or the new last
        // one.
        val selected =
            remaining.indexOfFirst { it.id == current.currentExercise?.id }.takeIf { it >= 0 }
                ?: index.coerceIn(0, max(0, remaining.lastIndex))
        _state.value =
            current.copy(
                exercises = remaining,
                selectedExerciseIndex = selected,
                undoDeletedSet = null,
                undoRemovedExercise =
                    RemovedExerciseUndo(index, removed, unlinked?.let { remaining[it].id }),
                stateRevision = current.stateRevision + 1,
            )
    }

    fun restoreRemovedExercise() {
        val current = _state.value
        val undo = current.undoRemovedExercise ?: return
        val list = current.exercises.toMutableList()
        var item = undo.item
        val group = item.supersetGroup
        if (group != null && list.none { it.supersetGroup == group }) {
            val partner = list.indexOfFirst {
                it.id == undo.unlinkedPartnerId && it.supersetGroup == null
            }
            if (partner >= 0) {
                list[partner] = list[partner].copy(supersetGroup = group)
            } else {
                item = item.copy(supersetGroup = null)
            }
        }
        val index = undo.index.coerceIn(0, list.size)
        list.add(index, item)
        // The partners can have moved away from the old place in the meantime.
        val restored = list.unlinkingSeparatedExercises()
        _state.value =
            current.copy(
                exercises = restored,
                selectedExerciseIndex = restored.indexOfFirst { it.id == item.id },
                undoRemovedExercise = null,
                stateRevision = current.stateRevision + 1,
            )
    }

    /**
     * Applies the suggested reset or lighter start. Sets that are planned even lighter keep their
     * weight. Open planned warm-up sets follow the new weight, unless they were edited.
     */
    fun applyManualStagnationReset(exerciseIndex: Int, store: GymStore) {
        val item = _state.value.exercises.getOrNull(exerciseIndex) ?: return
        if (item.resetWeight == null && item.resetReps == null) return
        val kind = weightKind(item, store)
        var workingIndex = 0
        val updatedSets =
            item.sets.map { row ->
                if (row.type != SetType.working) return@map row
                val reps = item.resetReps?.let { it.getOrElse(workingIndex) { item.repRange.min } }
                workingIndex++
                if (row.isCompleted) return@map row
                val weight =
                    item.resetWeight?.let {
                        ProgressionEngine.lighterLoad(row.suggestedWeight, it, kind)
                    }
                row.copy(
                    weight = weight ?: row.weight,
                    suggestedWeight = weight ?: row.suggestedWeight,
                    reps = reps ?: row.reps,
                    suggestedReps = reps ?: row.suggestedReps,
                    // A repetition reset keeps the weight, so a reduction can still be undone.
                    beforeReduction =
                        row.beforeReduction
                            .takeIf { weight == null }
                            ?.copy(reps = reps, suggestedReps = reps),
                )
            }
        mutateExercise(exerciseIndex) {
            val answered =
                it.copy(
                    sets = updatedSets,
                    isStagnating = false,
                    resetWeight = null,
                    resetReps = null,
                )
            if (item.resetWeight == null) return@mutateExercise answered
            val withWarmUps =
                answered.refreshingPlannedWarmUps(_state.value.gymId, store, keepsEdited = true)
            if (item.breakWeeks != null) {
                withWarmUps
            } else {
                withWarmUps.copy(
                    rationale = ProgressionRationale.HoldAndAddRep,
                    rationaleBeforeReduction = null,
                )
            }
        }
    }

    fun dismissStagnation(exerciseIndex: Int) {
        mutateExercise(exerciseIndex) {
            it.copy(
                isStagnating = false,
                resetWeight = null,
                resetReps = null,
                rationale =
                    if (it.breakWeeks != null) it.rationale else ProgressionRationale.HoldAndAddRep,
            )
        }
    }

    fun applyAllBreakWeights(store: GymStore) {
        openBreakIndices().forEach { applyManualStagnationReset(it, store) }
        dismissBreakNotice()
    }

    fun keepAllWeightsAfterBreak() {
        openBreakIndices().forEach(::dismissStagnation)
        dismissBreakNotice()
    }

    /** Leaves the decision to the suggestion of each exercise. */
    fun dismissBreakNotice() {
        _state.value = _state.value.copy(showsBreakNotice = false)
    }

    private fun openBreakIndices(): List<Int> {
        val exercises = _state.value.exercises
        return exercises.indices.filter { exercises[it].hasOpenBreakWeight }
    }

    /**
     * Uses another variant from now on. Sets already logged stay with the variant they were done
     * with.
     */
    fun continueWithVariant(exerciseIndex: Int, variantId: UUID, store: GymStore) {
        val item = _state.value.exercises.getOrNull(exerciseIndex) ?: return
        val variant =
            store.state.value.snapshot.variants.firstOrNull { it.id == variantId } ?: return
        replaceOpenSets(exerciseIndex, item.exerciseId, variant, store)
    }

    /**
     * Switches the variant including the sets already logged. Open sets get the suggestion of the
     * new variant.
     */
    fun selectVariant(exerciseIndex: Int, variantId: UUID, store: GymStore) {
        val current = _state.value
        val item = current.exercises.getOrNull(exerciseIndex) ?: return
        val variant =
            store.state.value.snapshot.variants.firstOrNull { it.id == variantId } ?: return
        val fresh = freshItem(item, variant, item.repRange, store)
        var workingIndex = -1
        val updatedSets =
            item.sets.map { row ->
                if (row.type == SetType.working) workingIndex += 1
                if (row.type == SetType.working && !row.isCompleted) {
                    val target = fresh.sets.getOrElse(workingIndex) { fresh.sets.last() }
                    row.copy(
                        weight = target.weight,
                        reps = target.reps,
                        suggestedWeight = target.suggestedWeight,
                        suggestedReps = target.suggestedReps,
                        prefilledWeight = null,
                        beforeReduction = null,
                    )
                } else {
                    row
                }
            }
        mutateExercise(exerciseIndex) {
            it.copy(
                    variantId = variant.id,
                    rationale = fresh.rationale,
                    rationaleBeforeReduction = null,
                    isStagnating = fresh.isStagnating,
                    resetWeight = fresh.resetWeight,
                    resetReps = fresh.resetReps,
                    previousSets = fresh.previousSets,
                    sets = updatedSets,
                )
                .refreshingPlannedWarmUps(current.gymId, store)
        }
        recomputeRule4Reduction(exerciseIndex, store)
        carryLoggedWeightForward(exerciseIndex)
    }

    fun updateNote(exerciseIndex: Int, note: String) {
        mutateExercise(exerciseIndex) { it.copy(note = note) }
    }

    /**
     * Skips only the open sets of an exercise. Skipping the current one moves on to the next open
     * exercise.
     */
    fun toggleSkipExercise(exerciseIndex: Int) {
        mutateExercise(exerciseIndex) { it.copy(isSkipped = !it.isSkipped) }
        val state = _state.value
        if (
            state.selectedExerciseIndex == exerciseIndex && state.currentExercise?.isSkipped == true
        ) {
            nextOpenExerciseIndex(exerciseIndex)?.let(::selectExercise)
        }
    }

    /**
     * Replaces an exercise for this session. Sets already logged stay, and the new exercise takes
     * over the open ones.
     */
    fun substituteExercise(exerciseIndex: Int, newExerciseId: UUID, store: GymStore) {
        val current = _state.value
        val variant = preferredVariant(newExerciseId, current.gymId, current.trainingDayId, store)
        replaceOpenSets(exerciseIndex, newExerciseId, variant, store)
    }

    /**
     * Without logged sets the new entry takes the place of the exercise, otherwise it follows the
     * logged ones.
     */
    private fun replaceOpenSets(
        exerciseIndex: Int,
        exerciseId: UUID,
        variant: Variant?,
        store: GymStore,
    ) {
        val current = _state.value
        val item = current.exercises.getOrNull(exerciseIndex) ?: return
        val restSeconds =
            if (exerciseId == item.exerciseId) item.restSeconds
            else
                RestDuration.resolve(
                    sessionOverride = item.restOverride,
                    exerciseDefault =
                        store.state.value.snapshot.exercises.defaultRestSecondsOf(exerciseId),
                )
        val logged = item.sets.filter { it.isCompleted }
        val loggedWorkingCount = logged.count { it.type == SetType.working }
        val replacement =
            buildExerciseItem(
                    exerciseId = exerciseId,
                    variant = variant,
                    setsCount = item.plannedSets - loggedWorkingCount,
                    repRange = item.repRange,
                    restSeconds = restSeconds,
                    supersetGroup = item.supersetGroup,
                    note = if (logged.isEmpty()) item.note else "",
                    isPlanned = item.isPlanned,
                    gymId = _state.value.gymId,
                    trainingDayId = _state.value.trainingDayId,
                    store = store,
                )
                .copy(planIndex = item.planIndex, restOverride = item.restOverride)
                .addingWarmUpSets(
                    item.openPlannedWarmUpCount,
                    isPlanned = true,
                    gymId = current.gymId,
                    store = store,
                )
        val list = current.exercises.toMutableList()
        var selected = current.selectedExerciseIndex
        if (logged.isEmpty()) {
            list[exerciseIndex] = replacement
        } else {
            list[exerciseIndex] =
                item.copy(sets = logged, plannedSets = loggedWorkingCount, supersetGroup = null)
            list.add(exerciseIndex + 1, replacement)
            if (selected >= exerciseIndex) selected += 1
        }
        _state.value =
            current.copy(
                exercises = list,
                selectedExerciseIndex = selected,
                continuedExerciseId =
                    if (current.continuedExerciseId == item.id) replacement.id
                    else current.continuedExerciseId,
                stateRevision = current.stateRevision + 1,
            )
    }

    /**
     * Moves only this exercise; a superset with another exercise in between dissolves. Keeps the
     * selection.
     */
    fun moveExercise(fromIndex: Int, toIndex: Int) = reorder {
        it.movingExercise(fromIndex, toIndex)
    }

    /** Applies a new order or grouping of the same exercises. */
    private fun reorder(change: (List<ActiveExerciseItem>) -> List<ActiveExerciseItem>) {
        val current = _state.value
        val list = change(current.exercises)
        if (list == current.exercises) return
        val selectedId = current.currentExercise?.id
        _state.value =
            current.copy(
                exercises = list,
                selectedExerciseIndex = list.indexOfFirst { it.id == selectedId }.coerceAtLeast(0),
                stateRevision = current.stateRevision + 1,
            )
    }

    fun addExerciseToSession(exerciseId: UUID, store: GymStore) {
        val current = _state.value
        val item =
            buildExerciseItem(
                exerciseId = exerciseId,
                variant = preferredVariant(exerciseId, current.gymId, current.trainingDayId, store),
                setsCount = 3,
                repRange = RepRange.HYPERTROPHY,
                restSeconds = store.state.value.snapshot.exercises.defaultRestSecondsOf(exerciseId),
                supersetGroup = null,
                note = "",
                isPlanned = false,
                gymId = current.gymId,
                trainingDayId = current.trainingDayId,
                store = store,
            )
        val updated = current.exercises + item
        _state.value =
            current.copy(
                exercises = updated,
                selectedExerciseIndex = updated.lastIndex,
                stateRevision = current.stateRevision + 1,
            )
    }

    // MARK: - Session-level supersets (never mutates saved plan)

    fun supersetPartnerIndices(exerciseIndex: Int): List<Int> {
        val exercises = _state.value.exercises
        val group = exercises.getOrNull(exerciseIndex)?.supersetGroup ?: return emptyList()
        return exercises.indices.filter {
            exercises[it].supersetGroup == group && !exercises[it].isSkipped
        }
    }

    fun pillLabel(index: Int): String =
        _state.value.exercises.supersetLabels().getOrElse(index) { "" }

    fun splitSuperset(exerciseIndex: Int) = reorder { exercises ->
        val group = exercises.getOrNull(exerciseIndex)?.supersetGroup ?: return@reorder exercises
        val list = exercises.toMutableList()
        list[exerciseIndex] = list[exerciseIndex].copy(supersetGroup = null)
        val remaining = list.indices.filter { list[it].supersetGroup == group }
        if (remaining.size == 1) {
            list[remaining[0]] = list[remaining[0]].copy(supersetGroup = null)
        }
        list.gatheringSupersets()
    }

    /**
     * Links two exercises and brings them next to each other, so that the order matches how they
     * are done.
     */
    fun linkSuperset(indexA: Int, indexB: Int) = reorder { it.linkingSuperset(indexA, indexB) }

    // MARK: - Ongoing notification snapshot & direct check-off

    fun currentNotificationSnapshot(store: GymStore): WorkoutNotificationSnapshot {
        val current = _state.value
        val target = nextNotificationTarget()
        if (target == null) {
            return WorkoutNotificationSnapshot(
                exerciseName = current.title,
                setLabel = "",
                targetSummary = "",
                completedSets = current.completedWorkingSetCount,
                totalSets = current.totalWorkingSetCount,
                canCheckOff = false,
                isWorkoutComplete = current.allPlannedSetsCompleted,
            )
        }
        val (exIdx, setIdx) = target
        val item = current.exercises[exIdx]
        val row = item.sets[setIdx]
        val exName =
            store.state.value.snapshot.exercises.firstOrNull { it.id == item.exerciseId }?.name
                ?: current.title
        val variant =
            item.variantId?.let { vid ->
                store.state.value.snapshot.variants.firstOrNull { it.id == vid }
            }
        val kind = variant?.weightKind ?: WeightKind.absolute
        val weight = row.weight ?: row.suggestedWeight
        val reps = row.reps ?: row.suggestedReps
        val summary =
            if (kind == WeightKind.bodyweight) {
                "${AppFormatting.bodyweightLabel()} × ${reps ?: item.repRange.min}"
            } else {
                weightAndReps(weight, reps, kind, store)
            }
        val suggestionSummary =
            if (variant == null || kind == WeightKind.bodyweight || row.suggestedWeight == null) {
                null
            } else {
                weightAndReps(row.suggestedWeight, row.suggestedReps ?: reps, kind, store).takeIf {
                    it != summary
                }
            }
        val canCheckOff =
            variant != null && (kind == WeightKind.bodyweight || weight != null) && reps != null
        return WorkoutNotificationSnapshot(
            exerciseName =
                listOfNotNull(exName, store.state.value.variantLabel(item.variantId))
                    .joinToString(" · "),
            setLabel = setLabel(item.sets, setIdx),
            targetSummary = summary,
            suggestionSummary = suggestionSummary,
            completedSets = current.completedWorkingSetCount,
            totalSets = current.totalWorkingSetCount,
            canCheckOff = canCheckOff,
            isWorkoutComplete = false,
        )
    }

    fun checkOffCurrentSetFromNotification(store: GymStore): Boolean {
        val target = nextNotificationTarget() ?: return false
        val (exIdx, setIdx) = target
        if (_state.value.selectedExerciseIndex != exIdx) {
            selectExercise(exIdx)
        }
        val snap = currentNotificationSnapshot(store)
        if (!snap.canCheckOff) return false
        toggleCheckOff(exIdx, setIdx, store)
        return true
    }

    private fun weightAndReps(
        weight: Double?,
        reps: Int?,
        kind: WeightKind,
        store: GymStore,
    ): String {
        val weightText = AppFormatting.formatWeight(weight, kind, weightUnit(store))
        return if (reps != null) "$weightText × $reps" else weightText
    }

    /**
     * Logs the next set with the suggested instead of the entered values, if the notification
     * offers that.
     */
    fun useSuggestionFromNotification(store: GymStore): Boolean {
        val (exIdx, setIdx) = nextNotificationTarget() ?: return false
        if (currentNotificationSnapshot(store).suggestionSummary == null) return false
        selectExercise(exIdx)
        val row = _state.value.exercises[exIdx].sets[setIdx]
        updateSet(
            exerciseIndex = exIdx,
            setIndex = setIdx,
            weight = row.suggestedWeight,
            reps = row.suggestedReps ?: row.reps,
            rir = row.rir,
            confirmCheckOff = true,
            store = store,
        )
        return true
    }

    fun buildSession(): WorkoutSession {
        val current = _state.value
        val elapsed = max(0, Duration.between(current.startedAt, now()).seconds.toInt())
        val recordedExercises =
            current.exercises.mapNotNull { item ->
                val variantId = item.variantId ?: return@mapNotNull null
                val completedSets =
                    item.sets
                        .filter { it.isCompleted }
                        .map { row ->
                            WorkoutSet(
                                type = row.type,
                                weight = row.weight,
                                reps = row.reps,
                                rir = row.rir,
                            )
                        }
                if (completedSets.isEmpty()) return@mapNotNull null
                SessionExercise(
                    variantId = variantId,
                    supersetGroup = item.supersetGroup,
                    note = item.note.trim().ifEmpty { null },
                    sets = completedSets,
                )
            }
        return WorkoutSession(
            id = current.sessionId,
            planVersionId = current.planVersionId,
            trainingDayId = current.trainingDayId,
            gymId = current.gymId,
            name = current.title.takeIf { plannedWorkoutId != null },
            startedAt = current.startedAt,
            durationSeconds = elapsed,
            exercises = recordedExercises,
        )
    }

    /**
     * Exercises as the user left them, to compare them with the plan. Empty when a draft of an
     * older app version does not say where the exercises come from.
     */
    fun workoutLayout(): List<WorkoutLayoutEntry> {
        val exercises = _state.value.exercises
        if (exercises.any { it.isPlanned && it.planIndex == null }) return emptyList()
        return exercises.map { item ->
            val workingSets = item.sets.filter { it.type == SetType.working }
            WorkoutLayoutEntry(
                planIndex = item.planIndex,
                exerciseId = item.exerciseId,
                workingSets = workingSets.size,
                hasLoggedWorkingSet = workingSets.any { it.isCompleted },
                repRange = item.repRange,
                supersetGroup = item.supersetGroup,
            )
        }
    }

    /**
     * Stores the workout and returns it, or `null` when that failed. Only now the variants it was
     * done with become available in its gym, so that one that was only tried out or chosen by
     * mistake leaves no trace.
     */
    fun saveSession(store: GymStore): WorkoutSession? {
        val session = buildSession()
        store.saveSession(session, workoutLayout(), plannedWorkoutId)
        if (session !in store.state.value.snapshot.sessions) return null
        session.gymId?.let { gymId ->
            session.exercises.forEach { store.adoptVariant(it.variantId, gymId) }
        }
        return session
    }

    fun makeDraft(restTimerState: RestTimerState): ActiveWorkoutDraft {
        val current = _state.value
        return ActiveWorkoutDraft(
            sessionId = current.sessionId,
            title = current.title,
            planVersionId = current.planVersionId,
            trainingDayId = current.trainingDayId,
            gymId = current.gymId,
            startedAt = current.startedAt,
            selectedExerciseIndex = current.selectedExerciseIndex,
            exercises = current.exercises,
            restTimerState = restTimerState,
            continuedExerciseId = current.continuedExerciseId,
            plannedWorkoutId = plannedWorkoutId,
        )
    }

    /**
     * Without a suggestion, open working sets start with the weight of the last logged working set.
     * Weights the user already entered for a later set stay untouched.
     */
    private fun carryLoggedWeightForward(exerciseIndex: Int) {
        val sets = _state.value.exercises.getOrNull(exerciseIndex)?.sets ?: return
        val lastLogged = sets.indexOfLast { it.type == SetType.working && it.isCompleted }
        val weight = sets.getOrNull(lastLogged)?.weight ?: return
        val updatedSets = sets.mapIndexed { index, row ->
            val isUntouched = row.weight == null || row.weight == row.prefilledWeight
            if (
                index > lastLogged &&
                    row.type == SetType.working &&
                    row.suggestedWeight == null &&
                    isUntouched
            ) {
                row.copy(weight = weight, prefilledWeight = weight)
            } else {
                row
            }
        }
        mutateExercise(exerciseIndex) { it.copy(sets = updatedSets) }
    }

    /**
     * Rule 4: lowers the open working sets while a completed working set is below the rep range,
     * and raises their repetitions to at least its lower end. Once that set was corrected they get
     * their former values back. Values the user entered stay untouched.
     */
    private fun recomputeRule4Reduction(exerciseIndex: Int, store: GymStore) {
        val item = _state.value.exercises.getOrNull(exerciseIndex) ?: return
        val variant =
            store.state.value.snapshot.variants.firstOrNull { it.id == item.variantId } ?: return
        val completedWorking =
            item.sets
                .filter { it.type == SetType.working && it.isCompleted }
                .map { WorkoutSet(SetType.working, it.weight, it.reps, rir = it.rir) }
        fun isOpen(row: ActiveSetRow) = row.type == SetType.working && !row.isCompleted
        val planned = item.sets.map { if (isOpen(it)) it.withoutReduction() else it }
        val plannedTargets =
            planned.filter(::isOpen).map { SetTarget(it.suggestedWeight, it.suggestedReps) }
        val targets =
            if (store.state.value.suggestsWeights) {
                ProgressionEngine.suggestRemainingSets(
                    variant,
                    item.repRange,
                    completedWorking,
                    plannedTargets,
                    weightUnit(store),
                )
            } else {
                null
            }
        val remaining = targets.orEmpty().iterator()
        val updatedSets = planned.map {
            if (targets != null && isOpen(it)) it.reducedTo(remaining.next()) else it
        }
        // Sets that were planned lighter anyway are not adjusted.
        val lowersWeight =
            targets != null &&
                (targets.isEmpty() || targets.map { it.weight } != plannedTargets.map { it.weight })
        val formerRationale = item.rationaleBeforeReduction ?: item.rationale
        mutateExercise(exerciseIndex) {
            it.copy(
                sets = updatedSets,
                rationale =
                    if (lowersWeight) ProgressionRationale.InSessionReduction(item.repRange.min)
                    else formerRationale,
                rationaleBeforeReduction = formerRationale.takeIf { lowersWeight },
            )
        }
    }

    private fun handleSetLogged(exerciseIndex: Int, type: SetType, store: GymStore) {
        val item = _state.value.exercises[exerciseIndex]
        _state.value = _state.value.copy(continuedExerciseId = item.id)
        if (type == SetType.working) {
            handleSupersetAlternationAndRest(exerciseIndex, store)
        } else {
            val restSeconds = ProgressionEngine.restSecondsAfterWarmUp(item.restSeconds)
            val suppressRest = restSeconds <= 0 || !_state.value.hasOpenWorkingSet
            onSetRestEvent?.invoke(restEvent(restSeconds, suppressRest, store))
        }
    }

    /** Rest before the next set of the workout, which can belong to another exercise. */
    private fun restEvent(
        restSeconds: Int,
        suppressRest: Boolean,
        store: GymStore,
    ): CompletedSetRestEvent {
        val next = currentNotificationSnapshot(store)
        val current =
            store.state.value.snapshot.exercises.firstOrNull {
                it.id == _state.value.currentExercise?.exerciseId
            }
        return CompletedSetRestEvent(
            exerciseName =
                if (nextNotificationTarget() != null) next.exerciseName else current?.name ?: "",
            nextSetLabel = next.setLabel,
            targetSummary = next.targetSummary,
            restSeconds = restSeconds,
            suppressRest = suppressRest,
        )
    }

    private fun handleSupersetAlternationAndRest(exerciseIndex: Int, store: GymStore) {
        val restSeconds = _state.value.exercises[exerciseIndex].restSeconds
        val partners = supersetPartnerIndices(exerciseIndex)
        var isLastInRound = true
        if (partners.size >= 2) {
            val pos = partners.indexOf(exerciseIndex)
            isLastInRound = pos == partners.lastIndex
            val nextPartner = partners[(pos + 1) % partners.size]
            if (nextUnloggedSetIndex(nextPartner) != null) {
                selectExercise(nextPartner)
                val partnerId = _state.value.exercises[nextPartner].id
                _state.value = _state.value.copy(continuedExerciseId = partnerId)
            }
        }
        val suppressRest = restSeconds <= 0 || !isLastInRound || !_state.value.hasOpenWorkingSet
        onSetRestEvent?.invoke(restEvent(restSeconds, suppressRest, store))
    }

    /**
     * Rest to start on request with the current exercise's rest duration, for example after
     * skipping a rest.
     */
    fun manualRestEvent(store: GymStore): CompletedSetRestEvent? {
        val item = _state.value.currentExercise ?: return null
        return restEvent(item.restSeconds, suppressRest = false, store)
    }

    /** "Warm-up" or the position among the planned working sets, for example "Set 3/4". */
    private fun setLabel(sets: List<ActiveSetRow>, index: Int): String {
        val isGerman = AppFormatting.isGermanLocale()
        if (sets[index].type == SetType.warmUp) return AppFormatting.warmUpLabel(isGerman)
        return AppFormatting.setProgressLabel(
            ordinal = sets.take(index + 1).count { it.type == SetType.working },
            total = sets.count { it.type == SetType.working },
            isGerman = isGerman,
        )
    }

    /**
     * The next open set in the order of the workout, starting with the exercise that is being
     * continued.
     */
    private fun nextNotificationTarget(): Pair<Int, Int>? {
        val exercises = _state.value.exercises
        val start =
            exercises.indexOfFirst { it.id == _state.value.continuedExerciseId }.coerceAtLeast(0)
        val order =
            (exercises.indices.drop(start) + exercises.indices.take(start)).filter {
                !exercises[it].isSkipped && exercises[it].nextUnloggedSetIndex != null
            }
        // Warm-ups that were left open come last.
        val target =
            order.firstOrNull { it == start || exercises[it].lastOpenWorkingSetIndex != null }
                ?: order.firstOrNull()
                ?: return null
        return exercises[target].nextUnloggedSetIndex?.let { target to it }
    }

    private fun mutateExercise(index: Int, transform: (ActiveExerciseItem) -> ActiveExerciseItem) {
        val current = _state.value
        if (index !in current.exercises.indices) return
        val list = current.exercises.toMutableList()
        list[index] = transform(list[index])
        _state.value = current.copy(exercises = list, stateRevision = current.stateRevision + 1)
    }

    companion object {
        fun startPlanDay(
            day: TrainingDay,
            planVersionId: UUID,
            gymId: UUID?,
            store: GymStore,
        ): ActiveWorkoutController =
            startPlanned(day, planVersionId, day.id, plannedWorkoutId = null, gymId, store)

        /** Like a free workout, a planned single workout belongs to no plan day. */
        fun startPlannedWorkout(
            workout: PlannedWorkout,
            gymId: UUID?,
            store: GymStore,
        ): ActiveWorkoutController =
            startPlanned(
                day = TrainingDay(name = workout.name, exercises = workout.exercises),
                planVersionId = null,
                trainingDayId = null,
                plannedWorkoutId = workout.id,
                gymId = gymId,
                store = store,
            )

        private fun startPlanned(
            day: TrainingDay,
            planVersionId: UUID?,
            trainingDayId: UUID?,
            plannedWorkoutId: UUID?,
            gymId: UUID?,
            store: GymStore,
        ): ActiveWorkoutController {
            val items =
                day.workoutExercises.mapIndexed { index, ex ->
                    buildExerciseItem(
                            exerciseId = ex.exerciseId,
                            variant = preferredVariant(ex.exerciseId, gymId, trainingDayId, store),
                            setsCount = ex.sets,
                            repRange = ex.repRange,
                            restSeconds = store.state.value.snapshot.exercises.restSecondsOf(ex),
                            supersetGroup = ex.supersetGroup,
                            note = ex.note ?: "",
                            isPlanned = true,
                            gymId = gymId,
                            trainingDayId = trainingDayId,
                            store = store,
                        )
                        .copy(planIndex = index, restOverride = ex.restSeconds)
                        .addingWarmUpSets(
                            ex.warmUpSets,
                            isPlanned = true,
                            gymId = gymId,
                            store = store,
                        )
                }
            return ActiveWorkoutController(
                initialState =
                    ActiveWorkoutState(
                        title = day.name,
                        planVersionId = planVersionId,
                        trainingDayId = trainingDayId,
                        plannedWorkoutId = plannedWorkoutId,
                        gymId = gymId,
                        startedAt = store.now(),
                        exercises = items,
                        showsBreakNotice = items.any { it.hasOpenBreakWeight },
                    ),
                now = store.now,
            )
        }

        fun startFreeWorkout(
            title: String,
            gymId: UUID?,
            store: GymStore,
        ): ActiveWorkoutController =
            ActiveWorkoutController(
                initialState =
                    ActiveWorkoutState(
                        title = title,
                        planVersionId = null,
                        trainingDayId = null,
                        gymId = gymId,
                        startedAt = store.now(),
                        exercises = emptyList(),
                    ),
                now = store.now,
            )

        fun restore(draft: ActiveWorkoutDraft, now: () -> Instant): ActiveWorkoutController {
            val clampedIndex =
                if (draft.selectedExerciseIndex in draft.exercises.indices)
                    draft.selectedExerciseIndex
                else 0
            return ActiveWorkoutController(
                initialState =
                    ActiveWorkoutState(
                        sessionId = draft.sessionId,
                        title = draft.title,
                        planVersionId = draft.planVersionId,
                        trainingDayId = draft.trainingDayId,
                        gymId = draft.gymId,
                        startedAt = draft.startedAt,
                        exercises = draft.exercises,
                        selectedExerciseIndex = clampedIndex,
                        continuedExerciseId = draft.continuedExerciseId,
                        plannedWorkoutId = draft.plannedWorkoutId,
                    ),
                now = now,
            )
        }

        private fun preferredVariant(
            exerciseId: UUID,
            gymId: UUID?,
            trainingDayId: UUID?,
            store: GymStore,
        ): Variant? {
            val snapshot = store.state.value.snapshot
            return VariantResolver.preferredVariant(
                exerciseId,
                gymId,
                trainingDayId,
                snapshot.variants,
                snapshot.sessions,
            )
        }

        /** Warm-ups stay grouped at the top, before the working sets. */
        private fun ActiveExerciseItem.addingWarmUpSets(
            count: Int,
            isPlanned: Boolean,
            gymId: UUID?,
            store: GymStore,
        ): ActiveExerciseItem {
            val existing = sets.count { it.type == SetType.warmUp }
            val added =
                (0 until count).map {
                    warmUpRow(existing + it, gymId, store).copy(isPlannedWarmUp = isPlanned)
                }
            val insertIndex =
                sets.indexOfFirst { it.type == SetType.working }.takeIf { it >= 0 } ?: sets.size
            return copy(sets = sets.take(insertIndex) + added + sets.drop(insertIndex))
        }

        /** Derives the open warm-up sets of the plan again after the variant or weight changed. */
        private fun ActiveExerciseItem.refreshingPlannedWarmUps(
            gymId: UUID?,
            store: GymStore,
            keepsEdited: Boolean = false,
        ): ActiveExerciseItem {
            var position = -1
            return copy(
                sets =
                    sets.map { row ->
                        if (row.type == SetType.warmUp) position += 1
                        if (!row.isPlannedWarmUp || row.isCompleted) return@map row
                        val isEdited =
                            row.weight != row.suggestedWeight || row.reps != row.suggestedReps
                        if (keepsEdited && isEdited) return@map row
                        warmUpRow(position, gymId, store).copy(id = row.id, isPlannedWarmUp = true)
                    }
            )
        }

        /**
         * A warm-up set derived from the first working set, following [existingWarmUps] other ones.
         */
        private fun ActiveExerciseItem.warmUpRow(
            existingWarmUps: Int,
            gymId: UUID?,
            store: GymStore,
        ): ActiveSetRow {
            val state = store.state.value
            val variant = state.snapshot.variants.firstOrNull { it.id == variantId }
            val workingWeight =
                sets
                    .firstOrNull { it.type == SetType.working }
                    ?.let { it.weight ?: it.suggestedWeight }
            val suggested =
                if (
                    variant != null &&
                        variant.weightKind != WeightKind.bodyweight &&
                        workingWeight != null &&
                        workingWeight > 0.0
                ) {
                    ProgressionEngine.suggestWarmUpSet(
                        workingWeight,
                        variant,
                        existingWarmUps,
                        state.snapshot.weightUnitForGym(gymId),
                    )
                } else {
                    null
                }
            val reps = suggested?.reps ?: 8
            return ActiveSetRow(
                type = SetType.warmUp,
                weight = suggested?.weight,
                reps = reps,
                suggestedWeight = suggested?.weight.takeIf { state.suggestsWeights },
                suggestedReps = reps.takeIf { state.suggestsWeights },
            )
        }

        private fun buildExerciseItem(
            exerciseId: UUID,
            variant: Variant?,
            setsCount: Int,
            repRange: RepRange,
            restSeconds: Int,
            supersetGroup: Int?,
            note: String,
            isPlanned: Boolean,
            gymId: UUID?,
            trainingDayId: UUID?,
            store: GymStore,
        ): ActiveExerciseItem {
            val snapshot = store.state.value.snapshot
            val unit = snapshot.weightUnitForGym(gymId)
            val history =
                variant?.let { snapshot.sessions.workingSetHistory(it.id, trainingDayId) }.orEmpty()
            val suggestsWeights = store.state.value.suggestsWeights
            val count = max(1, setsCount)
            val suggestion =
                variant
                    ?.takeIf { suggestsWeights }
                    ?.let {
                        ProgressionEngine.suggestNextSession(
                            it,
                            repRange,
                            setsCount,
                            history,
                            unit,
                            snapshot.sessions.trainingBreak(
                                exerciseId,
                                snapshot.exercises,
                                snapshot.variants,
                                store.now(),
                            ),
                            store.state.value.progressionOptions,
                        )
                    }
            val lastSession =
                variant
                    ?.takeIf { !suggestsWeights }
                    ?.let { ProgressionEngine.repeatLastSession(it, count, history, unit) }
                    .orEmpty()
            val rows =
                (0 until count).map { idx ->
                    val targetRep = suggestion?.targetReps?.getOrNull(idx) ?: repRange.min
                    if (suggestsWeights) {
                        ActiveSetRow(
                            type = SetType.working,
                            weight = suggestion?.weightOfSet(idx),
                            reps = targetRep,
                            suggestedWeight = suggestion?.weightOfSet(idx),
                            suggestedReps = targetRep,
                        )
                    } else {
                        val last = lastSession.getOrNull(idx)
                        ActiveSetRow(
                            type = SetType.working,
                            weight = last?.weight,
                            reps = last?.reps ?: repRange.min,
                        )
                    }
                }
            return ActiveExerciseItem(
                exerciseId = exerciseId,
                variantId = variant?.id,
                repRange = repRange,
                plannedSets = max(1, setsCount),
                restSeconds = restSeconds,
                supersetGroup = supersetGroup,
                note = note,
                isPlanned = isPlanned,
                rationale = suggestion?.rationale ?: ProgressionRationale.NoHistory,
                isStagnating = suggestion?.isStagnating ?: false,
                resetWeight = suggestion?.resetWeight,
                resetReps = suggestion?.resetReps,
                sets = rows,
                previousSets = history.lastOrNull().orEmpty(),
            )
        }
    }
}
