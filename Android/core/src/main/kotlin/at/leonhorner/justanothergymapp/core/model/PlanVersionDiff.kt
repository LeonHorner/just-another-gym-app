package at.leonhorner.justanothergymapp.core.model

import java.util.UUID

/** One changed setting of an exercise that is in both versions. */
sealed interface PlanFieldChange {
    data class WorkingSets(val old: Int, val new: Int) : PlanFieldChange

    data class WarmUpSets(val old: Int, val new: Int) : PlanFieldChange

    data class Reps(val old: RepRange, val new: RepRange) : PlanFieldChange

    /** Null when the plan sets no rest. */
    data class Rest(val old: Int?, val new: Int?) : PlanFieldChange

    /** Null when there is no note. */
    data class Note(val old: String?, val new: String?) : PlanFieldChange
}

/** Position in the old and in the new version, counted from 1. */
data class PlanMove(val old: Int, val new: Int)

/** One changed exercise of a training day. */
sealed interface PlanExerciseDiff {
    data class Added(val exercise: PlanExercise) : PlanExerciseDiff

    data class Removed(val exercise: PlanExercise) : PlanExerciseDiff

    /**
     * [replacedExerciseId] is set when another exercise took its place. [move] is null when the
     * order stayed.
     */
    data class Changed(
        val exerciseId: UUID,
        val replacedExerciseId: UUID? = null,
        val fields: List<PlanFieldChange> = emptyList(),
        val move: PlanMove? = null,
    ) : PlanExerciseDiff
}

/** One changed training day. */
sealed interface PlanDayDiff {
    data class Added(val day: TrainingDay) : PlanDayDiff

    data class Removed(val day: TrainingDay) : PlanDayDiff

    /** What changed in a training day that is in both versions. */
    data class Changed(
        val name: String,
        /** Set when the day was renamed. */
        val oldName: String? = null,
        /** Null when the order of the days stayed. */
        val move: PlanMove? = null,
        /** Added and changed exercises in their new order, then the removed ones. */
        val exercises: List<PlanExerciseDiff> = emptyList(),
        /**
         * All supersets of the new version, empty when none is left; null when they stayed the
         * same.
         */
        val supersets: List<List<UUID>>? = null,
    ) : PlanDayDiff
}

/** A version of a plan with its differences to the version before it. */
data class PlanHistoryEntry(
    /** Counted from 1 for the initial version. */
    val number: Int,
    val version: PlanVersion,
    /** Null for the initial version, empty when days and exercises stayed the same. */
    val changes: List<PlanDayDiff>?,
)

/** All versions, the newest first. */
val Plan.history: List<PlanHistoryEntry>
    get() {
        val ordered = versions.sortedBy { it.createdAt }
        return ordered
            .mapIndexed { index, version ->
                PlanHistoryEntry(
                    number = index + 1,
                    version = version,
                    changes = ordered.getOrNull(index - 1)?.let(version::changesSince),
                )
            }
            .reversed()
    }

/**
 * Added and changed days in their new order, then the removed ones. Unchanged days are left out.
 */
fun PlanVersion.changesSince(old: PlanVersion): List<PlanDayDiff> {
    val pairs = matchDays(old.days, days)
    val moves = moves(pairs)
    val current = days.mapIndexedNotNull { index, day ->
        val oldIndex = pairs[index]
        if (oldIndex == null) PlanDayDiff.Added(day)
        else dayChanges(old.days[oldIndex], day, moves[index])
    }
    return current + old.days.without(pairs.values).map { PlanDayDiff.Removed(it) }
}

/**
 * Old index for each new index. Days keep their id when a plan is changed. Applied AI proposals used
 * to have new ids, so the remaining days are matched by their name in order.
 */
private fun matchDays(old: List<TrainingDay>, new: List<TrainingDay>): Map<Int, Int> {
    val pairs = mutableMapOf<Int, Int>()
    val open = old.indices.toMutableList()
    fun match(isSame: (TrainingDay, TrainingDay) -> Boolean) {
        new.forEachIndexed { index, day ->
            if (index in pairs) return@forEachIndexed
            val oldIndex = open.firstOrNull { isSame(old[it], day) } ?: return@forEachIndexed
            pairs[index] = oldIndex
            open.remove(oldIndex)
        }
    }
    match { a, b -> a.id == b.id }
    match { a, b -> a.name.trim().lowercase() == b.name.trim().lowercase() }
    return pairs
}

/** Null when nothing changed. */
private fun dayChanges(old: TrainingDay, new: TrainingDay, move: PlanMove?): PlanDayDiff.Changed? {
    val pairs = matchExercises(old.exercises, new.exercises)
    val moves = moves(pairs)
    val current =
        new.exercises.mapIndexedNotNull { index, exercise ->
            val previous = pairs[index]?.let(old.exercises::get)
            if (previous == null) {
                PlanExerciseDiff.Added(exercise)
            } else {
                PlanExerciseDiff.Changed(
                        exerciseId = exercise.exerciseId,
                        replacedExerciseId =
                            previous.exerciseId.takeIf { it != exercise.exerciseId },
                        fields = fieldChanges(previous, exercise),
                        move = moves[index],
                    )
                    .takeIf {
                        it.replacedExerciseId != null || it.fields.isNotEmpty() || it.move != null
                    }
            }
        }
    val result =
        PlanDayDiff.Changed(
            name = new.name,
            oldName = old.name.takeIf { it.trim() != new.name.trim() },
            move = move,
            exercises =
                current + old.exercises.without(pairs.values).map { PlanExerciseDiff.Removed(it) },
            supersets = supersetChange(old.exercises, new.exercises, pairs),
        )
    return result.takeIf { it != PlanDayDiff.Changed(new.name) }
}

/**
 * Old index for each new index. An exercise that is on the day more than once is matched in order.
 * A removed and an added exercise at the same place are a replacement, if there is only one of
 * each.
 */
private fun matchExercises(old: List<PlanExercise>, new: List<PlanExercise>): Map<Int, Int> {
    val pairs = mutableMapOf<Int, Int>()
    val open = old.indices.toMutableList()
    new.forEachIndexed { index, exercise ->
        val oldIndex = open.firstOrNull { old[it].exerciseId == exercise.exerciseId }
        if (oldIndex != null) {
            pairs[index] = oldIndex
            open.remove(oldIndex)
        }
    }

    // The place of an unmatched exercise is the old index of the closest matched one above it.
    val kept = pairs.values.toSet()
    val removed = open.groupBy { index -> (index downTo 0).firstOrNull { it in kept } }
    val added =
        new.indices
            .filter { it !in pairs }
            .groupBy { index -> (index downTo 0).firstNotNullOfOrNull { pairs[it] } }
    added.forEach { (place, indices) ->
        val candidates = removed[place].orEmpty()
        if (indices.size == 1 && candidates.size == 1) pairs[indices[0]] = candidates[0]
    }
    return pairs
}

/** The new supersets if their members differ, not counting exercises that were removed. */
private fun supersetChange(
    old: List<PlanExercise>,
    new: List<PlanExercise>,
    pairs: Map<Int, Int>,
): List<List<UUID>>? {
    val oldGroups =
        supersets(pairs.map { (index, oldIndex) -> index to old[oldIndex].supersetGroup })
    val newGroups = supersets(new.mapIndexed { index, exercise -> index to exercise.supersetGroup })
    if (oldGroups.map { it.toSet() }.toSet() == newGroups.map { it.toSet() }.toSet()) return null
    return newGroups.map { group -> group.map { new[it].exerciseId } }
}

/** Groups with at least two exercises, in the order of their first one. */
private fun supersets(members: List<Pair<Int, Int?>>): List<List<Int>> =
    members
        .filter { it.second != null }
        .groupBy({ it.second }, { it.first })
        .values
        .filter { it.size >= 2 }

private fun fieldChanges(old: PlanExercise, new: PlanExercise): List<PlanFieldChange> =
    listOfNotNull(
        PlanFieldChange.WarmUpSets(old.warmUpSets, new.warmUpSets).takeIf { it.old != it.new },
        PlanFieldChange.WorkingSets(old.sets, new.sets).takeIf { it.old != it.new },
        PlanFieldChange.Reps(old.repRange, new.repRange).takeIf { it.old != it.new },
        PlanFieldChange.Rest(old.restSeconds, new.restSeconds).takeIf { it.old != it.new },
        PlanFieldChange.Note(old.visibleNote, new.visibleNote).takeIf { it.old != it.new },
    )

private val PlanExercise.visibleNote: String?
    get() = note?.trim()?.takeIf { it.isNotEmpty() }

/**
 * The fewest moves that explain the new order, by new index. Neighbors that only gave way did not
 * move. [pairs] maps new to old indices.
 */
private fun moves(pairs: Map<Int, Int>): Map<Int, PlanMove> {
    val items = pairs.toList().sortedBy { it.first }
    // Longest run in the old order. Among equally long ones, those that keep more positions win.
    val weights = mutableListOf<Int>()
    val previous = mutableListOf<Int?>()
    items.forEachIndexed { index, (new, old) ->
        val best = (0 until index).filter { items[it].second < old }.maxByOrNull { weights[it] }
        val own = items.size + 1 + if (old == new) 1 else 0
        weights += own + (best?.let(weights::get) ?: 0)
        previous += best
    }
    val staying =
        generateSequence(weights.indices.maxByOrNull { weights[it] }) { previous[it] }.toSet()
    return items
        .filterIndexed { index, _ -> index !in staying }
        .associate { (new, old) -> new to PlanMove(old + 1, new + 1) }
}

private fun <T> List<T>.without(indices: Collection<Int>): List<T> = filterIndexed { index, _ ->
    index !in indices
}
