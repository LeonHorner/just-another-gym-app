package at.leonhorner.justanothergymapp.core.statistics

import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightMath
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.core.model.entryUnit
import at.leonhorner.justanothergymapp.core.model.expressedIn
import at.leonhorner.justanothergymapp.core.model.fromKilograms
import at.leonhorner.justanothergymapp.core.model.loadableSets
import at.leonhorner.justanothergymapp.core.model.toKilograms
import at.leonhorner.justanothergymapp.core.model.workingSetHistory
import at.leonhorner.justanothergymapp.core.progression.ProgressionEngine
import at.leonhorner.justanothergymapp.core.progression.ProgressionOptions
import java.time.Instant
import java.time.ZoneId
import java.time.temporal.ChronoUnit
import java.util.UUID
import kotlin.math.floor
import kotlin.math.max

/** Rolling window used for muscle-group volume statistics. */
enum class StatisticsPeriod(val dayCount: Int) {
    week(7),
    fourWeeks(28),
    twelveWeeks(84);

    val weekCount: Double
        get() = dayCount / 7.0
}

/** Aggregated working sets and tonnage for one muscle group within a period. */
data class MuscleVolume(
    val muscle: String,
    /** Effective weekly working sets (primary counts `1.0`, secondary counts `0.5`). */
    val workingSets: Double,
    /** Effective weekly tonnage in kilograms (primary counts `1.0`, secondary counts `0.5`). */
    val tonnage: Double,
)

/** One historical data point for a variant's progress chart. */
data class VariantProgressPoint(
    val sessionId: UUID,
    val date: Instant,
    val topSetWeight: Double,
    val topSetReps: Int,
    val estimated1RM: Double,
)

/** A weight-and-repetition pair used in personal record summaries. */
data class WeightRepsRecord(
    val weight: Double,
    val reps: Int,
)

/** All-time personal records for a single exercise variant. */
data class VariantRecords(
    val bestWeight: Double,
    val bestWeightReps: Int,
    val bestRepsAtWeight: WeightRepsRecord,
    val bestEstimated1RM: Double,
)

/** Days elapsed since a specific plan training day was last performed. */
data class DayRecency(
    val dayId: UUID,
    val dayName: String,
    val daysSinceLastSession: Int?,
)

/** Training frequency summary over a rolling window (defaults to 12 weeks). */
data class FrequencySummary(
    val sessionsPerWeek: Double,
    val totalSessionsInWindow: Int,
    val daysSinceTrainingDay: List<DayRecency>,
)

/** Summary of a variant currently flagged for stagnation on a training day. */
data class StagnatingVariant(
    val variantId: UUID,
    val workingWeight: Double,
    val resetWeight: Double?,
    val sessionsWithoutProgress: Int,
    /** Unit in which the working weight was entered and the reset weight can be loaded. */
    val weightUnit: WeightUnit = WeightUnit.kg,
    /**
     * `null` when the variant was last trained in a free workout and is on no current training day.
     */
    val trainingDayId: UUID? = null,
    /** Repetitions per set for a reset at the same weight, instead of [resetWeight]. */
    val resetReps: List<Int>? = null,
)

/** Pure, clock-injected statistical calculations over training history. */
object StatisticsEngine {
    /** Estimates 1-repetition maximum using the Epley formula. */
    fun estimated1RM(weight: Double, reps: Int): Double {
        if (weight <= 0.0 || reps <= 0) return 0.0
        if (reps == 1) return WeightMath.normalized(weight)
        return WeightMath.normalized(weight * (1.0 + reps / 30.0))
    }

    /**
     * Estimated weight for ten repetitions, from the same formula as [estimated1RM]. Only a working
     * set with an absolute weight has one: added weight and assistance say nothing about the whole
     * load without the body weight.
     */
    fun estimated10RM(set: WorkoutSet, kind: WeightKind): Double? {
        if (kind != WeightKind.absolute || set.type != SetType.working) return null
        val oneRM = estimated1RM(set.weight ?: 0.0, set.reps ?: 0)
        if (oneRM <= 0.0) return null
        return WeightMath.normalized(oneRM / (1.0 + 10 / 30.0))
    }

    /**
     * Repetitions at [newWeight] that match [reps] repetitions at [weight] by the estimated 1RM, to
     * the nearest whole number. 0 if already a single repetition would be more.
     */
    fun equivalentReps(weight: Double, reps: Int, newWeight: Double): Int? {
        val oneRM = estimated1RM(weight, reps)
        if (oneRM <= 0.0 || newWeight <= 0.0) return null
        val exact = 30.0 * (oneRM / newWeight - 1.0)
        // The formula treats a single repetition as the 1RM itself, so it stands at 0 instead of 1.
        if (exact < 1.0 - WeightMath.EPSILON) return if (exact < -0.5) 0 else 1
        return max(2, floor(exact + 0.5 + WeightMath.EPSILON).toInt())
    }

    /**
     * Compares a working set with the same set of the previous session. `null` if a value is
     * missing or the weights cannot be compared.
     */
    fun compareSets(set: WorkoutSet, previous: WorkoutSet, kind: WeightKind): SetComparison? {
        if (set.type != SetType.working || previous.type != SetType.working) return null
        val reps = set.reps?.takeIf { it > 0 } ?: return null
        val previousReps = previous.reps?.takeIf { it > 0 } ?: return null
        val matchingReps =
            if (kind == WeightKind.bodyweight) {
                previousReps
            } else {
                val weight = set.weight ?: return null
                val previousWeight = previous.weight ?: return null
                when {
                    WeightMath.areEqual(weight, previousWeight) -> previousReps
                    kind == WeightKind.absolute ->
                        equivalentReps(previousWeight, previousReps, weight)
                    else -> null
                }
            } ?: return null
        val tenRM = estimated10RM(set, kind)
        val previousTenRM = estimated10RM(previous, kind)
        return SetComparison(
            result =
                when {
                    reps > matchingReps -> SetComparison.Result.Better
                    reps == matchingReps -> SetComparison.Result.Equal
                    else -> SetComparison.Result.Lower
                },
            tenRMDifference =
                if (tenRM != null && previousTenRM != null)
                    WeightMath.normalized(tenRM - previousTenRM)
                else null,
            repsDifference = reps - previousReps,
        )
    }

    /**
     * Computes weekly-averaged effective working sets and tonnage per muscle group for [period].
     * Primary muscles count `1.0`; secondary muscles count `0.5`. Warm-up sets are excluded.
     */
    fun muscleVolume(
        sessions: List<WorkoutSession>,
        variants: List<Variant>,
        exercises: List<Exercise>,
        period: StatisticsPeriod,
        now: Instant,
        zoneId: ZoneId = ZoneId.systemDefault(),
    ): List<MuscleVolume> {
        val windowStart = now.atZone(zoneId).minusDays(period.dayCount.toLong()).toInstant()
        val variantById = variants.associateBy { it.id }
        val exerciseById = exercises.associateBy { it.id }
        val totalsByMuscle = HashMap<String, Pair<Double, Double>>()

        for (session in sessions) {
            if (session.startedAt.isBefore(windowStart) || session.startedAt.isAfter(now)) continue
            for (sessionExercise in session.exercises) {
                val variant = variantById[sessionExercise.variantId] ?: continue
                val exercise = exerciseById[variant.exerciseId] ?: continue
                val workingSets = sessionExercise.sets.filter { it.type == SetType.working }
                if (workingSets.isEmpty()) continue

                val setCount = workingSets.size.toDouble()
                val setTonnage = workingSets.sumOf { set ->
                    max(0.0, set.weight ?: 0.0) * max(0.0, (set.reps ?: 0).toDouble())
                }

                for (muscle in exercise.primaryMuscles) {
                    val current = totalsByMuscle[muscle] ?: (0.0 to 0.0)
                    totalsByMuscle[muscle] =
                        (current.first + setCount) to (current.second + setTonnage)
                }
                for (muscle in exercise.secondaryMuscles) {
                    if (exercise.primaryMuscles.contains(muscle)) continue
                    val current = totalsByMuscle[muscle] ?: (0.0 to 0.0)
                    totalsByMuscle[muscle] =
                        (current.first + setCount * 0.5) to (current.second + setTonnage * 0.5)
                }
            }
        }

        val weeks = period.weekCount
        return totalsByMuscle.entries
            .map { (muscle, totals) ->
                MuscleVolume(
                    muscle = muscle,
                    workingSets = WeightMath.normalized(totals.first / weeks),
                    tonnage = WeightMath.normalized(totals.second / weeks),
                )
            }
            .sortedWith { lhs, rhs ->
                if (!WeightMath.areEqual(lhs.workingSets, rhs.workingSets)) {
                    rhs.workingSets.compareTo(lhs.workingSets)
                } else {
                    lhs.muscle.compareTo(rhs.muscle)
                }
            }
    }

    /**
     * Returns chronological progress points (top set & Epley 1RM) for one variant across all
     * history. With assistance, the top set is the one with the least of it, and there is no
     * estimated 1RM.
     */
    fun progress(
        variantId: UUID,
        sessions: List<WorkoutSession>,
        kind: WeightKind = WeightKind.absolute,
    ): List<VariantProgressPoint> =
        sessions
            .sortedBy { it.startedAt }
            .mapNotNull { session ->
                progressPoint(session, session.exercises.filter { it.variantId == variantId }, kind)
            }

    /** [exercises] are the entries of one variant in [session]. */
    internal fun progressPoint(
        session: WorkoutSession,
        exercises: List<SessionExercise>,
        kind: WeightKind,
    ): VariantProgressPoint? {
        val workingSets = exercises.flatMap { ex -> ex.sets.filter { it.type == SetType.working } }
        val isAssisted = kind == WeightKind.assisted
        val (weight, reps) =
            (if (isAssisted) setWithLeastAssistance(workingSets)
            else bestSetByEstimated1RM(workingSets)) ?: return null
        return VariantProgressPoint(
            sessionId = session.id,
            date = session.startedAt,
            topSetWeight = WeightMath.normalized(weight),
            topSetReps = reps,
            estimated1RM = if (isAssisted) 0.0 else estimated1RM(weight, reps),
        )
    }

    /** Computes all-time personal records for a single variant. */
    fun records(
        variantId: UUID,
        sessions: List<WorkoutSession>,
    ): VariantRecords? {
        var bestWeight = -1.0
        var bestWeightReps = 0
        var bestReps = -1
        var bestRepsWeight = 0.0
        var best1RM = -1.0

        for (session in sessions) {
            for (sessionExercise in session.exercises) {
                if (sessionExercise.variantId != variantId) continue
                for (set in sessionExercise.sets) {
                    if (set.type != SetType.working) continue
                    val reps = set.reps ?: continue
                    if (reps <= 0) continue
                    val weight = max(0.0, set.weight ?: 0.0)
                    val e1rm = estimated1RM(weight, reps)

                    if (
                        weight > bestWeight + WeightMath.EPSILON ||
                            (WeightMath.areEqual(weight, bestWeight) && reps > bestWeightReps)
                    ) {
                        bestWeight = weight
                        bestWeightReps = reps
                    }
                    if (
                        reps > bestReps ||
                            (reps == bestReps && weight > bestRepsWeight + WeightMath.EPSILON)
                    ) {
                        bestReps = reps
                        bestRepsWeight = weight
                    }
                    if (e1rm > best1RM + WeightMath.EPSILON) {
                        best1RM = e1rm
                    }
                }
            }
        }

        if (bestWeight < 0.0 || bestReps < 0 || best1RM < 0.0) return null
        return VariantRecords(
            bestWeight = WeightMath.normalized(bestWeight),
            bestWeightReps = bestWeightReps,
            bestRepsAtWeight =
                WeightRepsRecord(
                    weight = WeightMath.normalized(bestRepsWeight),
                    reps = bestReps,
                ),
            bestEstimated1RM = WeightMath.normalized(best1RM),
        )
    }

    /**
     * Computes 12-week session frequency (including free workouts) and days since each plan day.
     */
    fun frequency(
        sessions: List<WorkoutSession>,
        activePlanVersion: PlanVersion?,
        now: Instant,
        zoneId: ZoneId = ZoneId.systemDefault(),
        period: StatisticsPeriod = StatisticsPeriod.twelveWeeks,
    ): FrequencySummary {
        val windowStart = now.atZone(zoneId).minusDays(period.dayCount.toLong()).toInstant()
        val countInWindow = sessions.count {
            !it.startedAt.isBefore(windowStart) && !it.startedAt.isAfter(now)
        }
        val perWeek = WeightMath.normalized(countInWindow / period.weekCount)

        val today = now.atZone(zoneId).toLocalDate()
        val recencies =
            (activePlanVersion?.days ?: emptyList()).map { day ->
                val lastSession =
                    sessions
                        .filter { it.trainingDayId == day.id && !it.startedAt.isAfter(now) }
                        .maxByOrNull { it.startedAt }
                val daysSince = lastSession?.let { session ->
                    val sessionDay = session.startedAt.atZone(zoneId).toLocalDate()
                    max(0L, ChronoUnit.DAYS.between(sessionDay, today)).toInt()
                }
                DayRecency(
                    dayId = day.id,
                    dayName = day.name,
                    daysSinceLastSession = daysSince,
                )
            }

        return FrequencySummary(
            sessionsPerWeek = perWeek,
            totalSessionsInWindow = countInWindow,
            daysSinceTrainingDay = recencies,
        )
    }

    /**
     * Lists all variants that currently meet the stagnation rule (three sessions without progress).
     * Each of [currentTrainingDays] with the variant is judged on its own, like the suggestions of
     * that day. A variant on none of them is judged for the day of its last session. With [options]
     * that lead to a heavier start, the variant is not listed.
     */
    fun stagnatingVariants(
        variants: List<Variant>,
        sessions: List<WorkoutSession>,
        currentTrainingDays: List<TrainingDay> = emptyList(),
        options: ProgressionOptions = ProgressionOptions(),
    ): List<StagnatingVariant> = variants.flatMap { variant ->
        val uses = sessions.filter { session ->
            session.exercises.any { exercise ->
                exercise.variantId == variant.id && exercise.sets.any { it.type == SetType.working }
            }
        }
        val lastUse = uses.maxByOrNull { it.startedAt } ?: return@flatMap emptyList()
        val trainedDayIds = uses.mapNotNull { it.trainingDayId }.toSet()
        val currentDays = currentTrainingDays.filter { it.id in trainedDayIds }
        if (currentDays.isEmpty()) {
            listOfNotNull(stagnation(variant, lastUse.trainingDayId, null, uses, options))
        } else {
            currentDays.mapNotNull { day ->
                val planned = day.exercises.firstOrNull { it.exerciseId == variant.exerciseId }
                stagnation(variant, day.id, planned, uses, options)
            }
        }
    }

    private fun stagnation(
        variant: Variant,
        trainingDayId: UUID?,
        planned: PlanExercise?,
        sessions: List<WorkoutSession>,
        options: ProgressionOptions,
    ): StagnatingVariant? {
        val history = sessions.workingSetHistory(variant.id, trainingDayId)
        val lastWeight = history.lastOrNull()?.firstOrNull()?.weight ?: return null
        val unit = WeightUnit.entryUnit(lastWeight)
        val loadableHistory = history.map { variant.loadableSets(it, unit) }
        val startsHeavier =
            options.startsAtBestSet &&
                planned != null &&
                ProgressionEngine.betterLaterSetIndex(
                    loadableHistory.last(),
                    variant.weightKind,
                    planned.repRange,
                ) != null
        if (startsHeavier) return null
        val stagnation =
            ProgressionEngine.detectStagnation(
                loadableHistory,
                variant.weightKind,
                planned?.repRange,
            ) ?: return null
        val resetReps = planned?.let { stagnation.plannedResetReps(it.sets, it.repRange) }
        val resetWeight =
            if (resetReps != null) null
            else
                ProgressionEngine.computeResetWeight(
                    unit.fromKilograms(lastWeight),
                    variant.expressedIn(unit),
                )
        return StagnatingVariant(
            variantId = variant.id,
            workingWeight = lastWeight,
            resetWeight = resetWeight?.let { variant.toKilograms(it, unit) },
            sessionsWithoutProgress = ProgressionEngine.STAGNATION_SESSION_COUNT,
            weightUnit = unit,
            trainingDayId = trainingDayId,
            resetReps = resetReps,
        )
    }

    private fun setWithLeastAssistance(sets: List<WorkoutSet>): Pair<Double, Int>? =
        sets
            .mapNotNull { set ->
                set.reps
                    ?.takeIf { it > 0 }
                    ?.let { WeightMath.normalized(max(0.0, set.weight ?: 0.0)) to it }
            }
            .minWithOrNull(compareBy<Pair<Double, Int>> { it.first }.thenByDescending { it.second })

    /** Without weight, the set with the most repetitions. */
    private fun bestSetByEstimated1RM(sets: List<WorkoutSet>): Pair<Double, Int>? {
        var best: Triple<Double, Int, Double>? = null
        for (set in sets) {
            val reps = set.reps ?: continue
            if (reps <= 0) continue
            val weight = max(0.0, set.weight ?: 0.0)
            val score = estimated1RM(weight, reps)
            if (
                best == null ||
                    score > best.third + WeightMath.EPSILON ||
                    (WeightMath.areEqual(score, best.third) &&
                        (weight > best.first + WeightMath.EPSILON ||
                            (WeightMath.areEqual(weight, best.first) && reps > best.second)))
            ) {
                best = Triple(weight, reps, score)
            }
        }
        return best?.let { it.first to it.second }
    }
}
