package at.leonhorner.justanothergymapp.core.model

import java.time.Instant
import java.util.UUID

/** One exercise of a finished workout, in the order and grouping the user left it. */
data class WorkoutLayoutEntry(
    /** Position in [TrainingDay.workoutExercises] this entry comes from; null for an exercise added during the workout. */
    val planIndex: Int?,
    val exerciseId: UUID,
    /** Working sets including those that were left open. */
    val workingSets: Int,
    val hasLoggedWorkingSet: Boolean,
    val repRange: RepRange,
    val restSeconds: Int?,
    val supersetGroup: Int? = null,
)

/** One difference between a workout and its plan day. The user can take it over on its own. */
data class PlanChange(val id: Int, val kind: Kind, internal val slot: Int? = null) {
    sealed interface Kind {
        data class Substituted(val oldExerciseId: UUID, val newExerciseId: UUID) : Kind
        data class WorkingSets(val exerciseId: UUID, val old: Int, val new: Int) : Kind
        data class Added(val exercise: PlanExercise) : Kind
        data class Removed(val exerciseId: UUID) : Kind

        /** New order of the exercises that stay in the plan. */
        data class Order(val exerciseIds: List<UUID>) : Kind

        /** All supersets of the workout; empty when none is left. */
        data class Supersets(val groups: List<List<UUID>>) : Kind
    }
}

/** The exercises in the order a workout starts with: linked exercises are neighbors. */
val TrainingDay.workoutExercises: List<PlanExercise>
    get() = exercises.gatheringSupersets().unlinkingSeparatedExercises()

/** Structural differences between a finished workout and the plan day it was started from. */
class PlanUpdate private constructor(
    val planId: UUID,
    /** The day as it is in the plan now. */
    val day: TrainingDay,
    val changes: List<PlanChange>,
    private val workout: List<Slot>,
) {
    /** An exercise with a stable identity: its position in the plan day, or a higher number when it was added. */
    private data class Slot(val id: Int, val exercise: PlanExercise)

    /** The plan day with only the changes in [selectedIds]. */
    fun updatedDay(selectedIds: Set<Int>): TrainingDay {
        val selected = changes.filter { it.id in selectedIds }
        fun <T : PlanChange.Kind> slots(type: Class<T>) = selected.filter { type.isInstance(it.kind) }.map { it.slot }.toSet()
        val substituted = slots(PlanChange.Kind.Substituted::class.java)
        val resized = slots(PlanChange.Kind.WorkingSets::class.java)
        val added = slots(PlanChange.Kind.Added::class.java)
        val removed = slots(PlanChange.Kind.Removed::class.java)
        val takesOrder = selected.any { it.kind is PlanChange.Kind.Order }
        val takesSupersets = selected.any { it.kind is PlanChange.Kind.Supersets }

        val plan = day.workoutExercises
        val planOrder = plan.indices.toList()
        val workoutOrder = workout.map { it.id }
        val kept = workoutOrder.filter { it in plan.indices }
        val order = (if (takesOrder) kept else kept.sorted())
            .inserting(workoutOrder.filter { it in added }, reference = workoutOrder)
            .inserting(planOrder.filter { it !in kept && it !in removed }, reference = planOrder)

        val trained = workout.associateBy({ it.id }, { it.exercise })
        val exercises = order.map { slot ->
            val old = plan.getOrNull(slot)
            val new = trained[slot]
            val base = old ?: new!!
            base.copy(
                exerciseId = if (slot in substituted) new!!.exerciseId else base.exerciseId,
                sets = if (slot in resized) new!!.sets else base.sets,
                supersetGroup = if (takesSupersets) new?.supersetGroup else old?.supersetGroup,
            )
        }
        return day.copy(exercises = exercises.gatheringSupersets().unlinkingSeparatedExercises())
    }

    /** False when the selected changes only make sense together with others, for example a superset with a declined exercise. */
    fun changesDay(selectedIds: Set<Int>): Boolean = updatedDay(selectedIds).exercises != day.workoutExercises

    /** Whether [plan] still has the day the changes were detected for. */
    fun isOpen(plan: Plan): Boolean = plan.latestVersion?.days.orEmpty().contains(day)

    /** A new version of [plan] with the changes in [selectedIds]; null without a change or when the day was edited meanwhile. */
    fun newVersion(plan: Plan, selectedIds: Set<Int>, createdAt: Instant, reason: String): PlanVersion? {
        val days = plan.latestVersion?.days ?: return null
        if (!isOpen(plan) || !changesDay(selectedIds)) return null
        return PlanVersion(
            createdAt = createdAt,
            reason = reason,
            days = days.map { if (it.id == day.id) updatedDay(selectedIds) else it },
        )
    }

    companion object {
        /** Placeholder until the added exercises are numbered in workout order. */
        private const val ADDED = -1

        /**
         * Compares a workout with its plan day. Null for free workouts, without structural differences, and when the
         * day was changed or deleted since the workout started.
         */
        fun detect(planVersionId: UUID?, trainingDayId: UUID?, workout: List<WorkoutLayoutEntry>, plans: List<Plan>): PlanUpdate? {
            val plan = plans.firstOrNull { plan -> plan.versions.any { it.id == planVersionId } } ?: return null
            val source = plan.versions.first { it.id == planVersionId }.days.firstOrNull { it.id == trainingDayId }
            val day = plan.latestVersion?.days?.firstOrNull { it.id == trainingDayId } ?: return null
            if (day.exercises != source?.exercises) return null

            val planned = day.workoutExercises
            if (workout.none { it.hasLoggedWorkingSet } || workout.any { it.planIndex != null && it.planIndex !in planned.indices }) {
                return null
            }
            val slots = slots(planned, workout)
            val changes = changes(planned, slots)
            return if (changes.isEmpty()) null else PlanUpdate(plan.id, day, changes, slots)
        }

        /**
         * One slot per exercise. An exercise that was not trained is no wish to change the plan: a planned one stays
         * as planned, an added one is left out.
         */
        private fun slots(planned: List<PlanExercise>, workout: List<WorkoutLayoutEntry>): List<Slot> {
            val (fromPlan, added) = workout.withIndex().partition { it.value.planIndex != null }
            val parts = fromPlan.groupBy { it.value.planIndex!! }.flatMap { (index, entries) -> slotsOfPlanned(index, planned[index], entries) } +
                added.filter { it.value.hasLoggedWorkingSet }.map { it.index to Slot(ADDED, it.value.asPlanExercise()) }
            var nextId = planned.size
            val slots = parts.sortedBy { it.first }.map { (_, slot) -> if (slot.id == ADDED) slot.copy(id = nextId++) else slot }
            val unlinked = slots.map { it.exercise }.unlinkingSeparatedExercises()
            return slots.mapIndexed { index, slot -> slot.copy(exercise = unlinked[index]) }
        }

        /**
         * Switching the variant or substituting splits a planned exercise once sets are logged, so its entries belong
         * together. Returns the planned exercise, or its substitute, and other exercises trained in its place,
         * each with its position in the workout.
         */
        private fun slotsOfPlanned(
            index: Int,
            plan: PlanExercise,
            entries: List<IndexedValue<WorkoutLayoutEntry>>,
        ): List<Pair<Int, Slot>> {
            val trainedIds = entries.filter { it.value.hasLoggedWorkingSet }.map { it.value.exerciseId }.distinct()
            val owner = plan.exerciseId.takeIf { it in trainedIds } ?: trainedIds.firstOrNull()
                ?: return listOf(entries.first().index to Slot(index, plan.copy(supersetGroup = entries.group())))
            return trainedIds.map { exerciseId ->
                val own = entries.filter { it.value.exerciseId == exerciseId }
                if (exerciseId != owner) {
                    val exercise = own.first().value.asPlanExercise().copy(sets = own.sets(), supersetGroup = own.group())
                    return@map own.first().index to Slot(ADDED, exercise)
                }
                // Sets left open after a switch still count, also when a substitute took them over, but only up to the plan.
                val counted = entries.filter { it.value.exerciseId == exerciseId || it.value.exerciseId !in trainedIds }
                val trainedSets = own.filter { it.value.hasLoggedWorkingSet }.sets()
                val sets = maxOf(trainedSets, minOf(counted.sets(), plan.sets))
                val exercise = plan.copy(exerciseId = exerciseId, sets = sets, supersetGroup = counted.group())
                own.first().index to Slot(index, exercise)
            }
        }

        private fun changes(planned: List<PlanExercise>, slots: List<Slot>): List<PlanChange> {
            val result = mutableListOf<PlanChange>()
            fun add(kind: PlanChange.Kind, slot: Int? = null) {
                result += PlanChange(result.size, kind, slot)
            }
            slots.forEach { slot ->
                val old = planned.getOrNull(slot.id)
                val new = slot.exercise
                when {
                    old == null -> add(PlanChange.Kind.Added(new), slot.id)
                    else -> {
                        if (old.exerciseId != new.exerciseId) {
                            add(PlanChange.Kind.Substituted(old.exerciseId, new.exerciseId), slot.id)
                        }
                        if (old.sets != new.sets) {
                            add(PlanChange.Kind.WorkingSets(new.exerciseId, old.sets, new.sets), slot.id)
                        }
                    }
                }
            }
            val kept = slots.filter { it.id in planned.indices }
            planned.forEachIndexed { index, exercise ->
                if (kept.none { it.id == index }) add(PlanChange.Kind.Removed(exercise.exerciseId), index)
            }
            if (kept.map { it.id } != kept.map { it.id }.sorted()) {
                add(PlanChange.Kind.Order(kept.map { it.exercise.exerciseId }))
            }
            val plannedGroups = groups(kept.map { Slot(it.id, planned[it.id]) })
            val workoutGroups = groups(slots)
            if (plannedGroups.map { it.toSet() }.toSet() != workoutGroups.map { it.toSet() }.toSet()) {
                val exerciseIds = slots.associateBy({ it.id }, { it.exercise.exerciseId })
                add(PlanChange.Kind.Supersets(workoutGroups.map { group -> group.map(exerciseIds::getValue) }))
            }
            return result
        }

        private fun groups(slots: List<Slot>): List<List<Int>> = slots
            .filter { it.exercise.supersetGroup != null }
            .groupBy({ it.exercise.supersetGroup }, { it.id })
            .values
            .filter { it.size >= 2 }

        private fun List<IndexedValue<WorkoutLayoutEntry>>.sets(): Int = sumOf { it.value.workingSets }

        /** The logged part leaves the superset when an exercise is split, the part that continues stays in it. */
        private fun List<IndexedValue<WorkoutLayoutEntry>>.group(): Int? = mapNotNull { it.value.supersetGroup }.lastOrNull()

        private fun WorkoutLayoutEntry.asPlanExercise() =
            PlanExercise(exerciseId, workingSets, repRange, restSeconds, supersetGroup)

        /** Inserts each slot behind the closest one that precedes it in [reference], or at the front. */
        private fun List<Int>.inserting(slots: List<Int>, reference: List<Int>): List<Int> {
            val result = toMutableList()
            slots.forEach { slot ->
                val before = reference.take(reference.indexOf(slot)).lastOrNull { it in result }
                result.add(if (before == null) 0 else result.indexOf(before) + 1, slot)
            }
            return result
        }
    }
}
