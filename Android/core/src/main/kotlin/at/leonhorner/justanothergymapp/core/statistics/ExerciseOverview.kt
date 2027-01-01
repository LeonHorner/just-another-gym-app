package at.leonhorner.justanothergymapp.core.statistics

import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightMath
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import java.time.Instant
import java.time.ZoneId
import java.util.UUID

/** What the development of a variant is measured by. */
enum class TrendMetric {
    /** Estimated 1RM in kilograms. */
    Estimated1RM,
    /** Repetitions, for variants that were only trained without additional weight. */
    Reps,
    /** Assistance in kilograms as a negative number, because less assistance is more load. */
    Assistance,
}

/** Latest top set of a variant and its development in a period. */
data class VariantTrend(
    val variantId: UUID,
    val lastTrainedAt: Instant,
    /** Top set of the last session, with the weight as it was logged. */
    val topSetWeight: Double,
    val topSetReps: Int,
    val metric: TrendMetric,
    /** One value per session in the period, oldest first. A higher value is always better. */
    val values: List<Double>,
) {
    /** `null` when there are not two sessions in the period to compare. */
    val change: Double?
        get() = if (values.size > 1) WeightMath.normalized(values.last() - values.first()) else null
}

/** An exercise of a training day with the variant that stands for it. */
data class PlannedExerciseTrend(
    val exerciseId: UUID,
    /** `null` when the exercise was never trained. */
    val trend: VariantTrend?,
    val isStagnating: Boolean = false,
)

/** The exercises of one day of the active plan. */
data class PlannedDayTrends(
    val dayId: UUID,
    val dayName: String,
    val exercises: List<PlannedExerciseTrend>,
)

/** The exercises that the statistics show without searching for them. */
data class ExerciseOverview(
    /** In the order in which they were pinned. */
    val pinned: List<VariantTrend>,
    /** The days of the active plan that have exercises. */
    val days: List<PlannedDayTrends>,
    /** The day to show first: the one trained last, otherwise the first one. */
    val initialDayId: UUID?,
    /** Trained lately, but neither pinned nor shown for a day. */
    val recent: List<VariantTrend>,
) {
    companion object {
        /** How many recently trained variants are listed at most. */
        const val RECENT_LIMIT = 6
    }
}

/** What [points] of a variant with this kind of weight can be compared by. */
fun StatisticsEngine.trendMetric(
    points: List<VariantProgressPoint>,
    kind: WeightKind,
): TrendMetric =
    when {
        kind == WeightKind.assisted -> TrendMetric.Assistance
        points.any { it.estimated1RM > 0 } -> TrendMetric.Estimated1RM
        else -> TrendMetric.Reps
    }

/** The development of every variant with logged working sets, the one trained last first. */
fun StatisticsEngine.variantTrends(
    variants: List<Variant>,
    sessions: List<WorkoutSession>,
    now: Instant,
    zoneId: ZoneId = ZoneId.systemDefault(),
    period: StatisticsPeriod = StatisticsPeriod.twelveWeeks,
): List<VariantTrend> {
    val windowStart = now.atZone(zoneId).minusDays(period.dayCount.toLong()).toInstant()
    // Stored data can repeat an id after an import by an earlier version. The first entry counts.
    val kinds = variants.asReversed().associate { it.id to it.weightKind }

    val pointsByVariant = LinkedHashMap<UUID, MutableList<VariantProgressPoint>>()
    for (session in sessions.filter { !it.startedAt.isAfter(now) }.sortedBy { it.startedAt }) {
        for ((variantId, exercises) in session.exercises.groupBy { it.variantId }) {
            val kind = kinds[variantId] ?: continue
            val point = progressPoint(session, exercises, kind) ?: continue
            pointsByVariant.getOrPut(variantId) { mutableListOf() }.add(point)
        }
    }

    return pointsByVariant
        .map { (variantId, points) ->
            val last = points.last()
            val inPeriod = points.filter { !it.date.isBefore(windowStart) }
            val metric = trendMetric(inPeriod.ifEmpty { points }, kinds.getValue(variantId))
            VariantTrend(
                variantId = variantId,
                lastTrainedAt = last.date,
                topSetWeight = last.topSetWeight,
                topSetReps = last.topSetReps,
                metric = metric,
                values =
                    inPeriod.map {
                        when (metric) {
                            TrendMetric.Estimated1RM -> it.estimated1RM
                            TrendMetric.Reps -> it.topSetReps.toDouble()
                            TrendMetric.Assistance -> 0.0 - it.topSetWeight
                        }
                    },
            )
        }
        .sortedWith(
            compareByDescending<VariantTrend> { it.lastTrainedAt }
                .thenBy { it.variantId.toString() }
        )
}

/**
 * Chooses the exercises to show first: pinned ones, those of the active plan and others that were
 * trained in the period. Without any of them, the last trained ones are listed however long ago
 * that was.
 *
 * @param trends The result of [variantTrends].
 * @param trainingDays The days of the active plan.
 */
fun StatisticsEngine.exerciseOverview(
    trends: List<VariantTrend>,
    variants: List<Variant>,
    sessions: List<WorkoutSession>,
    trainingDays: List<TrainingDay>,
    pinnedVariantIds: List<UUID>,
    stagnating: List<StagnatingVariant>,
): ExerciseOverview {
    val trendByVariant = trends.associateBy { it.variantId }
    val variantsByExercise = variants.groupBy { it.exerciseId }
    val dayIds = trainingDays.map { it.id }.toSet()
    val latestFirst = sessions.sortedByDescending { it.startedAt }

    val days =
        trainingDays
            .filter { it.exercises.isNotEmpty() }
            .map { day ->
                val usedOnDay =
                    latestFirst
                        .filter { it.trainingDayId == day.id }
                        .flatMap { session -> session.exercises.map { it.variantId } }
                PlannedDayTrends(
                    dayId = day.id,
                    dayName = day.name,
                    exercises =
                        day.exercises
                            .distinctBy { it.exerciseId }
                            .map { planned ->
                                val candidates =
                                    variantsByExercise[planned.exerciseId]
                                        .orEmpty()
                                        .map { it.id }
                                        .filter { it in trendByVariant }
                                        .toSet()
                                // The variant of this day, because another day can use a
                                // different one.
                                val trend =
                                    usedOnDay
                                        .firstOrNull { it in candidates }
                                        ?.let(trendByVariant::get)
                                        ?: trends.firstOrNull { it.variantId in candidates }
                                PlannedExerciseTrend(
                                    exerciseId = planned.exerciseId,
                                    trend = trend,
                                    isStagnating =
                                        stagnating.any {
                                            it.variantId == trend?.variantId &&
                                                (it.trainingDayId == day.id ||
                                                    it.trainingDayId !in dayIds)
                                        },
                                )
                            },
                )
            }

    val pinned = pinnedVariantIds.mapNotNull(trendByVariant::get)
    val shown =
        (pinned.map { it.variantId } +
                days.flatMap { day -> day.exercises.mapNotNull { it.trend?.variantId } })
            .toSet()
    val others = trends.filter { it.variantId !in shown }
    val lately = others.filter { it.values.isNotEmpty() }

    return ExerciseOverview(
        pinned = pinned,
        days = days,
        initialDayId =
            latestFirst.firstNotNullOfOrNull { session ->
                session.trainingDayId?.takeIf { id -> days.any { it.dayId == id } }
            } ?: days.firstOrNull()?.dayId,
        recent =
            (if (lately.isEmpty() && shown.isEmpty()) others else lately).take(
                ExerciseOverview.RECENT_LIMIT
            ),
    )
}
