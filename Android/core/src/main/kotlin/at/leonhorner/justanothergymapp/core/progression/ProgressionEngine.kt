package at.leonhorner.justanothergymapp.core.progression

import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightMath
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.core.model.expressedIn
import at.leonhorner.justanothergymapp.core.model.loadableSets
import at.leonhorner.justanothergymapp.core.model.loadableValue
import at.leonhorner.justanothergymapp.core.model.toKilograms
import at.leonhorner.justanothergymapp.core.statistics.SetComparison
import at.leonhorner.justanothergymapp.core.statistics.StatisticsEngine
import kotlin.math.max
import kotlin.math.min
import kotlinx.serialization.Serializable

/** High-level recommendation for the next session's working weight. */
@Serializable
enum class ProgressionAction(val rawValue: String) {
    none("none"),
    increase("increase"),
    hold("hold"),
    decrease("decrease"),
}

/** Typed, localizable explanation of why a progression suggestion was produced. */
@Serializable
sealed class ProgressionRationale {
    @Serializable data object NoHistory : ProgressionRationale()

    @Serializable data object AllWorkingSetsReachedMax : ProgressionRationale()

    @Serializable data object LaterSetWasBetter : ProgressionRationale()

    @Serializable data object HoldAndAddRep : ProgressionRationale()

    @Serializable data object FirstSetBelowMin : ProgressionRationale()

    @Serializable
    data class StagnationDetected(val sessionsWithoutProgress: Int) : ProgressionRationale()

    @Serializable data class AfterBreak(val weeks: Int) : ProgressionRationale()

    @Serializable data class InSessionReduction(val repMin: Int) : ProgressionRationale()
}

/** Choices of the user for the suggestions. */
data class ProgressionOptions(
    /** Rule 9: start with the weight of a later set that was heavier and better than the first. */
    val startsAtBestSet: Boolean = true
)

/** Planned weight and repetitions of one working set. */
data class SetTarget(val weight: Double?, val reps: Int?)

/** Deterministic suggestion computed purely from the history of a single variant. */
data class ProgressionSuggestion(
    val action: ProgressionAction,
    val workingWeight: Double? = null,
    val targetReps: List<Int>? = null,
    /** Weight per set if a set does not use [workingWeight], otherwise `null`. */
    val targetWeights: List<Double>? = null,
    val isStagnating: Boolean = false,
    val resetWeight: Double? = null,
    /** Repetitions per set for a reset at the same weight, instead of [resetWeight]. */
    val resetReps: List<Int>? = null,
    val rationale: ProgressionRationale,
) {
    /** Suggested weight of the working set at [index]. */
    fun weightOfSet(index: Int): Double? = targetWeights?.getOrNull(index) ?: workingWeight
}

/** Sessions without progress and the kind of reset they suggest. */
data class Stagnation(
    /**
     * Repetitions per set of the last session for a reset at the same weight; `null` if the weight
     * is to be reset.
     */
    val resetReps: List<Int>?
) {
    /** [resetReps] for each set of the next session. Sets the last one did not have start low. */
    fun plannedResetReps(plannedSets: Int, repRange: RepRange): List<Int>? =
        resetReps?.let { reps ->
            List(max(0, plannedSets)) { reps.getOrElse(it) { repRange.min } }
        }
}

/** Derived warm-up set values. */
data class WarmUpSuggestion(
    val weight: Double,
    val reps: Int,
)

/**
 * Implements the normative double-progression rules documented in `docs/requirements.md` and
 * verified against `spec/progression/cases.json`.
 */
object ProgressionEngine {
    /** Minimum number of consecutive sessions without progress to trigger a stagnation flag. */
    const val STAGNATION_SESSION_COUNT: Int = 3

    /**
     * Computes the suggested weight and per-set repetition targets for the next session.
     *
     * @param history Logged sessions of the **same variant**, ordered oldest first.
     * @param trainingBreak Time since the exercise was last done; `null` ignores breaks.
     */
    fun suggestNextSession(
        variant: Variant,
        repRange: RepRange,
        plannedSets: Int,
        history: List<List<WorkoutSet>>,
        trainingBreak: TrainingBreak? = null,
        options: ProgressionOptions = ProgressionOptions(),
    ): ProgressionSuggestion {
        val workingSessions = history.mapNotNull { session ->
            val working = session.filter { it.type == SetType.working }
            working.ifEmpty { null }
        }

        // Rule 7: no history -> no suggestion.
        val lastWorkingSets =
            workingSessions.lastOrNull()
                ?: return ProgressionSuggestion(
                    action = ProgressionAction.none,
                    workingWeight = null,
                    targetReps = null,
                    isStagnating = false,
                    resetWeight = null,
                    rationale = ProgressionRationale.NoHistory,
                )

        // Rule 1: working weight is the first working set; warm-ups are ignored.
        val firstSet = lastWorkingSets[0]
        val lastWorkingWeight = firstSet.weight
        val firstReps = firstSet.reps ?: repRange.min

        if (trainingBreak != null && trainingBreak.pausesProgress) {
            return suggestAfterBreak(variant, repRange, plannedSets, lastWorkingSets, trainingBreak)
        }

        // Rule 9: a later set was heavier and better than the first -> start with its weight.
        if (options.startsAtBestSet) {
            betterLaterSetIndex(lastWorkingSets, variant.weightKind, repRange)?.let { best ->
                val weight = lastWorkingSets[best].weight?.let(WeightMath::normalized)
                return ProgressionSuggestion(
                    action = ProgressionAction.increase,
                    workingWeight = weight,
                    targetReps =
                        List(max(0, plannedSets)) { index ->
                            matchingReps(
                                lastWorkingSets.getOrNull(max(index, best)).takeIf {
                                    index < lastWorkingSets.size
                                },
                                weight,
                                variant.weightKind,
                                repRange,
                            )
                        },
                    rationale = ProgressionRationale.LaterSetWasBetter,
                )
            }
        }

        val stagnation = detectStagnation(workingSessions, variant.weightKind, repRange)
        val isStagnating = stagnation != null
        val resetReps = stagnation?.plannedResetReps(plannedSets, repRange)
        val resetWeight =
            if (isStagnating && resetReps == null) computeResetWeight(lastWorkingWeight, variant)
            else null

        // Rule 5: first working set below lower bound -> start one load step lower next session.
        if (firstReps < repRange.min) {
            val decreasedWeight = lastWorkingWeight?.let {
                WeightMath.previousLoadWeight(
                    from = it,
                    kind = variant.weightKind,
                    step = variant.weightStep,
                    availableWeights = variant.availableWeights,
                )
            }
            val targets =
                continuedTargets(
                    lastWorkingSets,
                    decreasedWeight,
                    plannedSets,
                    variant,
                    repRange,
                    isDecreased = true,
                )
            return ProgressionSuggestion(
                action = ProgressionAction.decrease,
                workingWeight = decreasedWeight,
                targetReps = targets.reps,
                targetWeights = targets.weights,
                isStagnating = isStagnating,
                resetWeight = resetWeight,
                rationale =
                    if (isStagnating) {
                        ProgressionRationale.StagnationDetected(STAGNATION_SESSION_COUNT)
                    } else {
                        ProgressionRationale.FirstSetBelowMin
                    },
            )
        }

        // Rule 2: all working sets at the working weight and at/above the upper bound -> increase
        // load.
        val allAtWorkingWeight = lastWorkingSets.all { set ->
            val setWeight = set.weight
            when {
                setWeight != null && lastWorkingWeight != null ->
                    WeightMath.areEqual(setWeight, lastWorkingWeight)
                setWeight == null && lastWorkingWeight == null ->
                    variant.weightKind == WeightKind.bodyweight
                else -> false
            }
        }
        val allAtMaxReps = lastWorkingSets.all { (it.reps ?: 0) >= repRange.max }

        if (allAtWorkingWeight && allAtMaxReps) {
            val increasedWeight = lastWorkingWeight?.let {
                WeightMath.nextLoadWeight(
                    from = it,
                    kind = variant.weightKind,
                    step = variant.weightStep,
                    availableWeights = variant.availableWeights,
                )
            }
            return ProgressionSuggestion(
                action = ProgressionAction.increase,
                workingWeight = increasedWeight,
                targetReps =
                    List(max(0, plannedSets)) { index ->
                        matchingReps(
                            lastWorkingSets.getOrNull(index),
                            increasedWeight,
                            variant.weightKind,
                            repRange,
                        )
                    },
                isStagnating = false,
                resetWeight = null,
                rationale = ProgressionRationale.AllWorkingSetsReachedMax,
            )
        }

        // Rule 3: otherwise keep the weights and add +1 rep per set (capped at max).
        val workingWeight = lastWorkingWeight?.let(WeightMath::normalized)
        val targets =
            continuedTargets(lastWorkingSets, workingWeight, plannedSets, variant, repRange)

        return ProgressionSuggestion(
            action = ProgressionAction.hold,
            workingWeight = workingWeight,
            targetReps = targets.reps,
            targetWeights = targets.weights,
            isStagnating = isStagnating,
            resetWeight = resetWeight,
            resetReps = resetReps,
            rationale =
                if (isStagnating) {
                    ProgressionRationale.StagnationDetected(STAGNATION_SESSION_COUNT)
                } else {
                    ProgressionRationale.HoldAndAddRep
                },
        )
    }

    private class Targets(val reps: List<Int>, val weights: List<Double>?)

    /**
     * Targets of the next session at [workingWeight] or, for a set that was lighter, at its own
     * weight. A lighter set at the upper end of [repRange] moves up one step until it has caught
     * up. Repetitions stay within the range.
     *
     * @param isDecreased [workingWeight] is less than in the last session, so heavier sets start
     *   low.
     * @param repeatsLast Neither adds repetitions nor moves a lighter set up.
     */
    private fun continuedTargets(
        lastSets: List<WorkoutSet>,
        workingWeight: Double?,
        plannedSets: Int,
        variant: Variant,
        repRange: RepRange,
        isDecreased: Boolean = false,
        repeatsLast: Boolean = false,
    ): Targets {
        val kind = variant.weightKind
        val weights = mutableListOf<Double?>()
        val reps = mutableListOf<Int>()
        for (index in 0 until max(0, plannedSets)) {
            val last = lastSets.getOrNull(index)
            if (last == null) {
                weights += weights.lastOrNull() ?: workingWeight
                reps += repRange.min
                continue
            }
            val lastWeight = last.weight
            val lastReps = last.reps
            val isLighter =
                workingWeight != null &&
                    lastWeight != null &&
                    WeightMath.isLighterLoad(lastWeight, workingWeight, kind)
            val continues =
                !isDecreased ||
                    (workingWeight != null &&
                        lastWeight != null &&
                        !WeightMath.isLighterLoad(workingWeight, lastWeight, kind))
            val raised =
                if (isLighter && !repeatsLast && (lastReps ?: 0) >= repRange.max) {
                    WeightMath.nextLoadWeight(
                            from = lastWeight,
                            kind = kind,
                            step = variant.weightStep,
                            availableWeights = variant.availableWeights,
                        )
                        ?.takeIf { WeightMath.isLighterLoad(lastWeight, it, kind) }
                        ?.let {
                            if (WeightMath.isLighterLoad(it, workingWeight, kind)) it
                            else workingWeight
                        }
                } else {
                    null
                }
            weights += raised ?: if (isLighter) WeightMath.normalized(lastWeight) else workingWeight
            reps +=
                when {
                    raised != null -> matchingReps(last, raised, kind, repRange)
                    continues && lastReps != null ->
                        (if (repeatsLast) lastReps else lastReps + 1).coerceIn(
                            repRange.min,
                            repRange.max,
                        )
                    else -> repRange.min
                }
        }
        val differs =
            workingWeight != null &&
                weights.any { it != null && !WeightMath.areEqual(it, workingWeight) }
        return Targets(reps, if (differs) weights.filterNotNull() else null)
    }

    /**
     * Rule 9: position of the best set after the first of [workingSets] that was heavier, reached
     * the lower end of [repRange] and has a clearly higher estimated 10RM. `null` without one, and
     * for weights that say nothing about the whole load.
     */
    fun betterLaterSetIndex(
        workingSets: List<WorkoutSet>,
        kind: WeightKind,
        repRange: RepRange,
    ): Int? {
        val first = workingSets.firstOrNull() ?: return null
        val firstWeight = first.weight ?: return null
        if (kind != WeightKind.absolute) return null
        return workingSets.indices
            .filter { index ->
                val set = workingSets[index]
                (set.weight ?: 0.0) > firstWeight + WeightMath.EPSILON &&
                    (set.reps ?: 0) >= repRange.min &&
                    StatisticsEngine.compareSets(set, first, kind)?.result ==
                        SetComparison.Result.Better
            }
            .maxByOrNull { StatisticsEngine.estimated10RM(workingSets[it], kind) ?: 0.0 }
    }

    /**
     * Repetitions at the increased [weight] that match the estimated 10RM of [lastSet], within
     * [repRange]. The lower end if there is nothing to compare: an additional planned set, or an
     * exercise whose load depends on the body weight.
     */
    private fun matchingReps(
        lastSet: WorkoutSet?,
        weight: Double?,
        kind: WeightKind,
        repRange: RepRange,
    ): Int {
        val lastWeight = lastSet?.weight
        val lastReps = lastSet?.reps
        if (kind != WeightKind.absolute || weight == null || lastWeight == null || lastReps == null)
            return repRange.min
        val reps =
            StatisticsEngine.equivalentReps(lastWeight, lastReps, weight) ?: return repRange.min
        return max(repRange.min, min(reps, repRange.max))
    }

    /**
     * Rule 8: after a break the last session is repeated without an increase. Only rule 5 still
     * lowers the weight. After a longer one a lighter weight is suggested as a reset.
     */
    private fun suggestAfterBreak(
        variant: Variant,
        repRange: RepRange,
        plannedSets: Int,
        lastWorkingSets: List<WorkoutSet>,
        trainingBreak: TrainingBreak,
    ): ProgressionSuggestion {
        val lastWeight = lastWorkingSets[0].weight
        val isBelowMin = (lastWorkingSets[0].reps ?: repRange.min) < repRange.min
        val lowered =
            lastWeight
                ?.takeIf { isBelowMin }
                ?.let {
                    WeightMath.previousLoadWeight(
                        from = it,
                        kind = variant.weightKind,
                        step = variant.weightStep,
                        availableWeights = variant.availableWeights,
                    )
                }
        val workingWeight = lowered ?: lastWeight?.let(WeightMath::normalized)
        val resetWeight =
            trainingBreak.weightReduction?.let {
                computeResetWeight(lastWeight, variant, reduction = it)
            }
        val targets =
            continuedTargets(
                lastWorkingSets,
                workingWeight,
                plannedSets,
                variant,
                repRange,
                isDecreased = isBelowMin,
                repeatsLast = true,
            )
        return ProgressionSuggestion(
            action = if (isBelowMin) ProgressionAction.decrease else ProgressionAction.hold,
            workingWeight = workingWeight,
            targetReps = targets.reps,
            targetWeights = targets.weights,
            resetWeight =
                resetWeight?.takeIf {
                    workingWeight != null && isUsableReset(it, workingWeight, variant.weightKind)
                },
            rationale = ProgressionRationale.AfterBreak(trainingBreak.exerciseWeeks),
        )
    }

    /**
     * Rule 4: if any working set in the current session fell below `repRange.min`, suggests one
     * step less load for the remaining sets of the same session. Returns `null` when no reduction
     * applies.
     */
    fun suggestNextSetWeight(
        variant: Variant,
        repRange: RepRange,
        currentSessionSets: List<WorkoutSet>,
    ): Double? {
        if (variant.weightKind == WeightKind.bodyweight) return null
        val workingSets = currentSessionSets.filter { it.type == SetType.working }
        val triggeredSet =
            workingSets.lastOrNull { (it.reps ?: repRange.min) < repRange.min } ?: return null
        val triggeredWeight = triggeredSet.weight ?: return null

        return WeightMath.previousLoadWeight(
            from = triggeredWeight,
            kind = variant.weightKind,
            step = variant.weightStep,
            availableWeights = variant.availableWeights,
        )
    }

    /**
     * Rule 4 for the open sets: the weight of [suggestNextSetWeight] and at least the lower end of
     * [repRange]. A set that was planned lighter keeps its weight. Returns `null` when no reduction
     * applies.
     *
     * @param plannedSets The open working sets as they were planned without a reduction.
     */
    fun suggestRemainingSets(
        variant: Variant,
        repRange: RepRange,
        currentSessionSets: List<WorkoutSet>,
        plannedSets: List<SetTarget>,
    ): List<SetTarget>? {
        val reduced = suggestNextSetWeight(variant, repRange, currentSessionSets) ?: return null
        return plannedSets.map {
            SetTarget(
                weight = lighterLoad(it.weight, reduced, variant.weightKind),
                reps = max(it.reps ?: repRange.min, repRange.min),
            )
        }
    }

    /**
     * The [planned] weight of a set if it is already lighter than [reduced], otherwise [reduced].
     * Keeps a reduction or a reset from raising a set.
     */
    fun lighterLoad(planned: Double?, reduced: Double, kind: WeightKind): Double =
        planned?.takeIf { WeightMath.isLighterLoad(it, reduced, kind) } ?: reduced

    /**
     * Rule 6: the last three sessions share the same working weight and neither the second nor the
     * third session beat the first on any working set, by repetitions or by load within [repRange].
     * A repetition reset starts the count again, and a session that leads to an increase never
     * stagnates. Without [repRange] only a weight reset is possible.
     *
     * @param workingSessions Working sets per session, oldest first, without empty sessions.
     */
    fun detectStagnation(
        workingSessions: List<List<WorkoutSet>>,
        kind: WeightKind,
        repRange: RepRange?,
    ): Stagnation? {
        fun beatsAnySet(session: List<WorkoutSet>, baseline: List<WorkoutSet>) =
            session.zip(baseline).any { (set, base) -> beats(set, base, kind, repRange?.min ?: 1) }
        var start = 0
        var hadRepetitionReset = false
        var stagnation: Stagnation? = null
        workingSessions.forEachIndexed { index, session ->
            val previous = workingSessions.getOrNull(index - 1)
            if (previous == null || !hasSameWeight(previous[0], session[0])) {
                start = index
                hadRepetitionReset = false
            } else if (
                stagnation?.resetReps != null &&
                    !beatsAnySet(session, previous) &&
                    dropsRepetitions(session, previous)
            ) {
                start = index
                hadRepetitionReset = true
            }
            val window =
                workingSessions.subList(start, index + 1).takeLast(STAGNATION_SESSION_COUNT)
            val isFlat =
                window.size >= STAGNATION_SESSION_COUNT &&
                    window.drop(1).none { beatsAnySet(it, window[0]) }
            stagnation =
                if (isFlat && !(repRange != null && isAtUpperEnd(session, repRange))) {
                    Stagnation(
                        repRange?.takeIf { !hadRepetitionReset }?.let { reducedReps(session, it) }
                    )
                } else {
                    null
                }
        }
        return stagnation
    }

    private fun hasSameWeight(lhs: WorkoutSet, rhs: WorkoutSet): Boolean {
        val left = lhs.weight
        val right = rhs.weight
        return if (left != null && right != null) WeightMath.areEqual(left, right)
        else left == right
    }

    private fun isAtUpperEnd(session: List<WorkoutSet>, repRange: RepRange): Boolean = session.all {
        hasSameWeight(it, session[0]) && (it.reps ?: 0) >= repRange.max
    }

    /** More repetitions, or more load with at least [minReps] repetitions. */
    private fun beats(
        set: WorkoutSet,
        baseline: WorkoutSet,
        kind: WeightKind,
        minReps: Int,
    ): Boolean {
        val reps = set.reps ?: 0
        if (reps > (baseline.reps ?: 0)) return true
        val weight = set.weight ?: return false
        val baselineWeight = baseline.weight ?: return false
        return reps >= minReps && WeightMath.isLighterLoad(baselineWeight, weight, kind)
    }

    /** At least one repetition less per set on average, as after a repetition reset. */
    private fun dropsRepetitions(
        session: List<WorkoutSet>,
        previous: List<WorkoutSet>,
    ): Boolean {
        val sets = session.zip(previous)
        return sets.sumOf { (set, base) -> (base.reps ?: 0) - (set.reps ?: 0) } >= sets.size
    }

    /** Fewer repetitions for sets that are all close to the upper end of the range, else `null`. */
    private fun reducedReps(sets: List<WorkoutSet>, repRange: RepRange): List<Int>? {
        val width = repRange.max - repRange.min
        if (width < 2 || !sets.all { hasSameWeight(it, sets[0]) }) return null
        val step = if (width < 4) 1 else 2
        val reps = sets.map { min(it.reps ?: 0, repRange.max) }
        val missing = reps.map { repRange.max - it }
        if (missing.any { it > step } || missing.sum() > sets.size) return null
        return reps.map { it - step }
    }

    /**
     * Computes a reset load that is lighter by [reduction] (more assistance for assisted), rounded
     * with ties down and at least one step lighter than the working weight. Returns null if there
     * is no lighter load.
     */
    fun computeResetWeight(
        workingWeight: Double?,
        variant: Variant,
        reduction: Double = 0.1,
    ): Double? {
        if (variant.weightKind == WeightKind.bodyweight || workingWeight == null) return null
        val factor = if (variant.weightKind == WeightKind.assisted) 1 + reduction else 1 - reduction
        val rounded =
            WeightMath.roundToNearest(
                target = workingWeight * factor,
                step = variant.weightStep,
                availableWeights = variant.availableWeights,
            )
        val oneStepLighter =
            WeightMath.previousLoadWeight(
                from = workingWeight,
                kind = variant.weightKind,
                step = variant.weightStep,
                availableWeights = variant.availableWeights,
            )
        return listOfNotNull(rounded, oneStepLighter).firstOrNull {
            isUsableReset(it, workingWeight, variant.weightKind)
        }
    }

    private fun isUsableReset(weight: Double, workingWeight: Double, kind: WeightKind): Boolean =
        when (kind) {
            WeightKind.assisted -> weight > workingWeight + WeightMath.EPSILON
            // Without any weight an absolute exercise has no load left.
            WeightKind.absolute ->
                weight > WeightMath.EPSILON && weight < workingWeight - WeightMath.EPSILON
            else -> weight < workingWeight - WeightMath.EPSILON
        }

    /**
     * Derives one suggested warm-up set from the working weight (first: 60 % × 8, subsequent: 75 %
     * × 5).
     */
    fun suggestWarmUpSet(
        workingWeight: Double,
        variant: Variant,
        existingWarmUpCount: Int,
    ): WarmUpSuggestion {
        val ratio = if (existingWarmUpCount == 0) 0.6 else 0.75
        val reps = if (existingWarmUpCount == 0) 8 else 5
        val rounded =
            WeightMath.roundToNearest(
                target = workingWeight * ratio,
                step = variant.weightStep,
                availableWeights = variant.availableWeights,
            ) ?: WeightMath.normalized(workingWeight * ratio)
        return WarmUpSuggestion(weight = rounded, reps = reps)
    }

    /**
     * Rest after a warm-up set: at most one minute, and never longer than the rest of the exercise.
     */
    fun restSecondsAfterWarmUp(exerciseRestSeconds: Int): Int = minOf(60, exerciseRestSeconds)

    /**
     * Suggestion for training in [unit]. History, result and variant are in kilograms; the rules
     * run on the numbers of [unit], so that the suggested weights can be loaded there.
     */
    fun suggestNextSession(
        variant: Variant,
        repRange: RepRange,
        plannedSets: Int,
        history: List<List<WorkoutSet>>,
        unit: WeightUnit,
        trainingBreak: TrainingBreak? = null,
        options: ProgressionOptions = ProgressionOptions(),
    ): ProgressionSuggestion {
        val suggestion =
            suggestNextSession(
                variant = variant.expressedIn(unit),
                repRange = repRange,
                plannedSets = plannedSets,
                history = history.map { variant.loadableSets(it, unit) },
                trainingBreak = trainingBreak,
                options = options,
            )
        return suggestion.copy(
            workingWeight = suggestion.workingWeight?.let { variant.toKilograms(it, unit) },
            targetWeights = suggestion.targetWeights?.map { variant.toKilograms(it, unit) },
            resetWeight = suggestion.resetWeight?.let { variant.toKilograms(it, unit) },
        )
    }

    /**
     * Working sets of the last session as the start values for training without suggestions.
     * Weights are in kilograms and can be loaded in [unit]. Sets the last session did not have
     * repeat its last one. Empty without history.
     */
    fun repeatLastSession(
        variant: Variant,
        plannedSets: Int,
        history: List<List<WorkoutSet>>,
        unit: WeightUnit,
    ): List<WorkoutSet> {
        val working =
            history
                .map { session -> session.filter { it.type == SetType.working } }
                .lastOrNull { it.isNotEmpty() } ?: return emptyList()
        return List(maxOf(0, plannedSets)) { index ->
            val set = working[minOf(index, working.lastIndex)]
            WorkoutSet(
                type = SetType.working,
                weight =
                    set.weight?.let {
                        variant.toKilograms(variant.loadableValue(it, unit), unit)
                    },
                reps = set.reps,
            )
        }
    }

    /** Rule 4 for training in [unit], with all weights in kilograms. */
    fun suggestNextSetWeight(
        variant: Variant,
        repRange: RepRange,
        currentSessionSets: List<WorkoutSet>,
        unit: WeightUnit,
    ): Double? =
        suggestNextSetWeight(
                variant = variant.expressedIn(unit),
                repRange = repRange,
                currentSessionSets = variant.loadableSets(currentSessionSets, unit),
            )
            ?.let { variant.toKilograms(it, unit) }

    /** Rule 4 for the open sets, for training in [unit]. All weights are in kilograms. */
    fun suggestRemainingSets(
        variant: Variant,
        repRange: RepRange,
        currentSessionSets: List<WorkoutSet>,
        plannedSets: List<SetTarget>,
        unit: WeightUnit,
    ): List<SetTarget>? =
        suggestRemainingSets(
                variant = variant.expressedIn(unit),
                repRange = repRange,
                currentSessionSets = variant.loadableSets(currentSessionSets, unit),
                plannedSets =
                    plannedSets.map { planned ->
                        planned.copy(
                            weight = planned.weight?.let { variant.loadableValue(it, unit) }
                        )
                    },
            )
            ?.map { target ->
                target.copy(weight = target.weight?.let { variant.toKilograms(it, unit) })
            }

    /** Warm-up set for training in [unit]. [workingWeight] and the result are in kilograms. */
    fun suggestWarmUpSet(
        workingWeight: Double,
        variant: Variant,
        existingWarmUpCount: Int,
        unit: WeightUnit,
    ): WarmUpSuggestion {
        val suggestion =
            suggestWarmUpSet(
                workingWeight = variant.loadableValue(workingWeight, unit),
                variant = variant.expressedIn(unit),
                existingWarmUpCount = existingWarmUpCount,
            )
        return suggestion.copy(weight = variant.toKilograms(suggestion.weight, unit))
    }
}
