package at.leonhorner.justanothergymapp.core.statistics

import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightMath
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.core.model.loadableSets
import at.leonhorner.justanothergymapp.core.model.toKilograms
import java.util.UUID
import kotlin.math.max

/** One way in which a variant went better than before. */
sealed interface WorkoutImprovement {
    /** True for all-time bests, false for progress over the previous session only. */
    val isRecord: Boolean
        get() =
            when (this) {
                is MoreWeight,
                is MoreReps -> false
                is RecordWeight,
                is RecordReps,
                is RecordEstimated1RM -> true
            }

    /** Converts numbers in [unit] to kilograms. */
    fun toKilograms(unit: WeightUnit): WorkoutImprovement =
        when (this) {
            is MoreWeight -> MoreWeight(unit.toKilograms(from), unit.toKilograms(to))
            is RecordWeight -> RecordWeight(unit.toKilograms(weight))
            is RecordEstimated1RM -> RecordEstimated1RM(unit.toKilograms(weight))
            is MoreReps,
            is RecordReps -> this
        }

    /** Heavier top set than in the previous session (for assisted variants: less assistance). */
    data class MoreWeight(val from: Double, val to: Double) : WorkoutImprovement

    /**
     * Additional repetitions at the same top weight, compared set by set with the previous session.
     */
    data class MoreReps(val gained: Int) : WorkoutImprovement

    /** Heaviest load ever logged for this variant. */
    data class RecordWeight(val weight: Double) : WorkoutImprovement

    /** Most repetitions in one set ever logged for a body weight variant. */
    data class RecordReps(val reps: Int) : WorkoutImprovement

    /** Highest estimated one-repetition maximum ever reached with this variant. */
    data class RecordEstimated1RM(val weight: Double) : WorkoutImprovement
}

/** What was logged for one variant in a finished workout and what improved. */
data class ExerciseSummary(
    val variantId: UUID,
    val workingSets: List<WorkoutSet>,
    /**
     * False when the variant was trained for the first time, so there is nothing to compare with.
     */
    val hasPreviousSession: Boolean,
    val improvements: List<WorkoutImprovement>,
)

/** Key figures of a finished workout. */
data class WorkoutSummary(
    val durationSeconds: Int?,
    val workingSetCount: Int,
    /** Sum of weight × repetitions. Assistance is not lifted weight and does not count. */
    val tonnage: Double,
    /** Exercises with at least one working set, in workout order. */
    val exercises: List<ExerciseSummary>,
) {
    val improvedExerciseCount: Int
        get() = exercises.count { it.improvements.isNotEmpty() }
}

/** Compares a finished workout with the earlier sessions of the same variants. */
object WorkoutSummaryEngine {
    /**
     * [sessions] are all logged sessions; [session] itself and later sessions are ignored. [unit]
     * is the unit of the gym. Weights entered in the other unit are compared by what can be loaded
     * there, so that rounding between units is no improvement. All results are in kilograms.
     */
    fun summarize(
        session: WorkoutSession,
        sessions: List<WorkoutSession>,
        variants: List<Variant>,
        unit: WeightUnit = WeightUnit.kg,
    ): WorkoutSummary {
        val variantById = variants.associateBy { it.id }
        val earlier =
            sessions
                .filter { it.id != session.id && it.startedAt.isBefore(session.startedAt) }
                .sortedBy { it.startedAt }

        val exercises = mutableListOf<ExerciseSummary>()
        var tonnage = 0.0
        for (variantId in session.exercises.map { it.variantId }.distinct()) {
            val kind = variantById[variantId]?.weightKind ?: WeightKind.absolute
            val sets = workingSets(variantId, session)
            if (sets.isEmpty()) continue
            val history = earlier.map { workingSets(variantId, it) }.filter { it.isNotEmpty() }
            val variant = variantById[variantId]
            val improvements =
                if (variant == null) {
                    improvements(sets, history, kind)
                } else {
                    improvements(
                            variant.loadableSets(sets, unit),
                            history.map { variant.loadableSets(it, unit) },
                            kind,
                        )
                        .map { it.toKilograms(unit) }
                }
            exercises +=
                ExerciseSummary(
                    variantId = variantId,
                    workingSets = sets,
                    hasPreviousSession = history.isNotEmpty(),
                    improvements = improvements,
                )
            if (kind == WeightKind.absolute || kind == WeightKind.added) {
                tonnage += sets.sumOf { max(0.0, it.weight ?: 0.0) * max(0, it.reps ?: 0) }
            }
        }

        return WorkoutSummary(
            durationSeconds = session.durationSeconds,
            workingSetCount = exercises.sumOf { it.workingSets.size },
            tonnage = WeightMath.normalized(tonnage),
            exercises = exercises,
        )
    }

    private fun workingSets(variantId: UUID, session: WorkoutSession): List<WorkoutSet> =
        session.exercises
            .filter { it.variantId == variantId }
            .flatMap { it.sets }
            .filter { it.type == SetType.working }

    private fun improvements(
        sets: List<WorkoutSet>,
        history: List<List<WorkoutSet>>,
        kind: WeightKind,
    ): List<WorkoutImprovement> {
        val previous = history.lastOrNull() ?: return emptyList()
        val earlierSets = history.flatten()
        val result = mutableListOf<WorkoutImprovement>()
        if (kind == WeightKind.bodyweight) {
            result += moreReps(sets, previous)
            val best = sets.maxOf { it.reps ?: 0 }
            if (best > earlierSets.maxOf { it.reps ?: 0 })
                result += WorkoutImprovement.RecordReps(best)
            return result
        }

        val top = topWeight(sets, kind) ?: return emptyList()
        val previousTop = topWeight(previous, kind) ?: return emptyList()
        if (isHeavier(top, previousTop, kind)) {
            result += WorkoutImprovement.MoreWeight(previousTop, top)
        } else if (WeightMath.areEqual(top, previousTop)) {
            result += moreReps(performedAt(top, sets), performedAt(top, previous))
        }

        val earlierTop = topWeight(earlierSets, kind)
        if (earlierTop != null && isHeavier(top, earlierTop, kind)) {
            result += WorkoutImprovement.RecordWeight(top)
        }
        // With assistance the logged weight is not the load, so an estimated maximum would be
        // meaningless.
        if (kind != WeightKind.assisted) {
            val best = bestEstimated1RM(sets)
            if (best > bestEstimated1RM(earlierSets) + WeightMath.EPSILON) {
                result += WorkoutImprovement.RecordEstimated1RM(best)
            }
        }
        return result
    }

    private fun moreReps(
        sets: List<WorkoutSet>,
        previous: List<WorkoutSet>,
    ): List<WorkoutImprovement> {
        val gained =
            sets.zip(previous).sumOf { (current, before) ->
                (current.reps ?: 0) - (before.reps ?: 0)
            }
        return if (gained > 0) listOf(WorkoutImprovement.MoreReps(gained)) else emptyList()
    }

    private fun performedAt(weight: Double, sets: List<WorkoutSet>): List<WorkoutSet> =
        sets.filter { set ->
            set.weight?.let { WeightMath.areEqual(it, weight) } ?: false
        }

    /** Hardest weight with at least one repetition: the highest load or the lowest assistance. */
    private fun topWeight(sets: List<WorkoutSet>, kind: WeightKind): Double? {
        val weights = sets.filter { (it.reps ?: 0) > 0 }.mapNotNull { it.weight }
        return if (kind == WeightKind.assisted) weights.minOrNull() else weights.maxOrNull()
    }

    private fun isHeavier(weight: Double, other: Double, kind: WeightKind): Boolean =
        if (kind == WeightKind.assisted) weight < other - WeightMath.EPSILON
        else weight > other + WeightMath.EPSILON

    private fun bestEstimated1RM(sets: List<WorkoutSet>): Double =
        sets.maxOfOrNull { StatisticsEngine.estimated1RM(it.weight ?: 0.0, it.reps ?: 0) } ?: 0.0
}
