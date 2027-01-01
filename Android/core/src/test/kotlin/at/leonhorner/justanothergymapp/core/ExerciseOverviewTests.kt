package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.core.statistics.StagnatingVariant
import at.leonhorner.justanothergymapp.core.statistics.StatisticsEngine
import at.leonhorner.justanothergymapp.core.statistics.TrendMetric
import at.leonhorner.justanothergymapp.core.statistics.VariantTrend
import at.leonhorner.justanothergymapp.core.statistics.exerciseOverview
import at.leonhorner.justanothergymapp.core.statistics.variantTrends
import java.time.Instant
import java.time.ZoneOffset
import java.util.UUID
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class ExerciseOverviewTests {
    private val now = Instant.parse("2026-12-21T12:00:00Z")
    private val bench = variant("Barbell")
    private val squat = variant("Barbell")
    private val row = variant("Cable")
    private val curl = variant("Dumbbell")

    private fun variant(equipment: String, kind: WeightKind = WeightKind.absolute) =
        Variant(exerciseId = UUID.randomUUID(), equipment = equipment, weightKind = kind)

    private fun session(
        daysAgo: Double,
        vararg sets: Pair<Variant, List<Pair<Double?, Int?>>>,
        day: TrainingDay? = null,
        type: SetType = SetType.working,
    ) =
        WorkoutSession(
            trainingDayId = day?.id,
            startedAt = now.minusSeconds((daysAgo * 86_400).toLong()),
            exercises =
                sets.map { (variant, sets) ->
                    SessionExercise(
                        variantId = variant.id,
                        sets = sets.map { WorkoutSet(type, it.first, it.second) },
                    )
                },
        )

    private fun day(name: String, vararg variants: Variant) =
        TrainingDay(
            name = name,
            exercises = variants.map { PlanExercise(it.exerciseId, 3, RepRange(8, 12)) },
        )

    private fun trends(variants: List<Variant>, vararg sessions: WorkoutSession) =
        StatisticsEngine.variantTrends(variants, sessions.toList(), now, ZoneOffset.UTC)

    private fun overview(
        variants: List<Variant>,
        sessions: List<WorkoutSession>,
        days: List<TrainingDay> = emptyList(),
        pinned: List<Variant> = emptyList(),
        stagnating: List<StagnatingVariant> = emptyList(),
    ) =
        StatisticsEngine.exerciseOverview(
            trends = trends(variants, *sessions.toTypedArray()),
            variants = variants,
            sessions = sessions,
            trainingDays = days,
            pinnedVariantIds = pinned.map { it.id },
            stagnating = stagnating,
        )

    private val List<VariantTrend>.ids
        get() = map { it.variantId }

    @Test
    fun theTrendComparesTheEstimated1RMOfTheFirstAndLastSessionInThePeriod() {
        val trend =
            trends(
                    listOf(bench),
                    session(2.0, bench to listOf(60.0 to 10, 70.0 to 6)),
                    session(40.0, bench to listOf(60.0 to 5)),
                    session(100.0, bench to listOf(20.0 to 5)),
                )
                .single()
        assertEquals(TrendMetric.Estimated1RM, trend.metric)
        assertEquals(listOf(70.0, 84.0), trend.values)
        assertEquals(14.0, trend.change)
        assertEquals(70.0 to 6, trend.topSetWeight to trend.topSetReps)
    }

    @Test
    fun aSessionExactlyAtTheStartOfThePeriodCountsAndAnEarlierOneDoesNot() {
        fun count(daysAgo: Double) =
            trends(listOf(bench), session(daysAgo, bench to listOf(60.0 to 10)))
                .single()
                .values
                .size
        assertEquals(1, count(84.0))
        assertEquals(0, count(84.01))
    }

    @Test
    fun aSingleSessionHasNoChange() {
        assertNull(trends(listOf(bench), session(1.0, bench to listOf(60.0 to 10))).single().change)
    }

    @Test
    fun withoutWeightTheMostRepetitionsCount() {
        val pullUp = variant("Bodyweight", WeightKind.bodyweight)
        val trend =
            trends(
                    listOf(pullUp),
                    session(9.0, pullUp to listOf(null to 6, null to 8)),
                    session(2.0, pullUp to listOf(null to 9, null to 11, null to 7)),
                )
                .single()
        assertEquals(TrendMetric.Reps, trend.metric)
        assertEquals(listOf(8.0, 11.0), trend.values)
        assertEquals(11, trend.topSetReps)
    }

    @Test
    fun lessAssistanceIsAnIncrease() {
        val dip = variant("Machine", WeightKind.assisted)
        val trend =
            trends(
                    listOf(dip),
                    session(9.0, dip to listOf(30.0 to 8, 35.0 to 12)),
                    session(2.0, dip to listOf(20.0 to 6, 20.0 to 8, 30.0 to 12)),
                )
                .single()
        assertEquals(TrendMetric.Assistance, trend.metric)
        assertEquals(10.0, trend.change)
        assertEquals(20.0 to 8, trend.topSetWeight to trend.topSetReps)
    }

    @Test
    fun aVariantThatWasNotTrainedInThePeriodKeepsItsKindOfTrend() {
        val trend = trends(listOf(bench), session(200.0, bench to listOf(60.0 to 10))).single()
        assertEquals(TrendMetric.Estimated1RM, trend.metric)
        assertEquals(60.0, trend.topSetWeight)
    }

    @Test
    fun theProgressOfAnAssistedVariantFollowsTheLeastAssistance() {
        val point =
            StatisticsEngine.progress(
                    bench.id,
                    listOf(session(2.0, bench to listOf(20.0 to 8, 30.0 to 12))),
                    WeightKind.assisted,
                )
                .single()
        assertEquals(20.0 to 0.0, point.topSetWeight to point.estimated1RM)
    }

    @Test
    fun warmUpsSetsWithoutRepetitionsFutureWorkoutsAndUnknownVariantsAreIgnored() {
        val trends =
            trends(
                listOf(bench),
                session(1.0, bench to listOf(60.0 to 10), type = SetType.warmUp),
                session(2.0, bench to listOf(60.0 to null)),
                session(-1.0, bench to listOf(60.0 to 10)),
                session(1.0, squat to listOf(60.0 to 10)),
            )
        assertTrue(trends.isEmpty())
    }

    @Test
    fun thePlanIsGroupedByDayAndStartsWithTheDayTrainedLast() {
        val push = day("Push", bench, curl)
        val pull = day("Pull", row)
        val result =
            overview(
                listOf(bench, row, curl),
                listOf(
                    session(1.0, row to listOf(50.0 to 10), day = pull),
                    session(3.0, bench to listOf(60.0 to 10), day = push),
                ),
                days = listOf(push, TrainingDay(name = "Rest"), pull),
            )
        assertEquals(listOf("Push", "Pull"), result.days.map { it.dayName })
        assertEquals(pull.id, result.initialDayId)
        assertEquals(
            listOf(bench.exerciseId to bench.id, curl.exerciseId to null),
            result.days[0].exercises.map { it.exerciseId to it.trend?.variantId },
        )
        assertTrue(result.recent.isEmpty())
    }

    @Test
    fun anUntrainedPlanStartsWithItsFirstDay() {
        val push = day("Push", bench)
        val result =
            overview(listOf(bench, row), emptyList(), days = listOf(push, day("Pull", row)))
        assertEquals(push.id, result.initialDayId)
    }

    @Test
    fun aDayShowsTheVariantThatWasTrainedOnItOtherwiseTheOneTrainedLast() {
        val machine = Variant(exerciseId = bench.exerciseId, equipment = "Machine")
        val push = day("Push", bench)
        val result =
            overview(
                listOf(bench, machine),
                listOf(
                    session(5.0, bench to listOf(60.0 to 10), day = push),
                    session(1.0, machine to listOf(40.0 to 10)),
                ),
                days = listOf(push, day("Other", bench)),
            )
        assertEquals(
            listOf(bench.id, machine.id),
            result.days.map { it.exercises.single().trend?.variantId },
        )
    }

    @Test
    fun anExerciseThatIsPlannedTwiceOnADayIsListedOnce() {
        val result = overview(listOf(bench), emptyList(), days = listOf(day("Push", bench, bench)))
        assertEquals(1, result.days.single().exercises.size)
    }

    @Test
    fun pinnedVariantsKeepTheirOrderAndAreNotRepeatedAsRecentlyTrained() {
        val result =
            overview(
                listOf(bench, squat, row, curl),
                listOf(
                    session(1.0, bench to listOf(60.0 to 10), row to listOf(50.0 to 10)),
                    session(200.0, squat to listOf(90.0 to 5)),
                ),
                pinned = listOf(squat, curl, bench),
            )
        // The curl was never trained, so there is nothing to show.
        assertEquals(listOf(squat.id, bench.id), result.pinned.ids)
        assertEquals(listOf(row.id), result.recent.ids)
    }

    @Test
    fun aPinnedVariantStaysInTheListOfItsDay() {
        val push = day("Push", bench)
        val result =
            overview(
                listOf(bench),
                listOf(session(1.0, bench to listOf(60.0 to 10), day = push)),
                days = listOf(push),
                pinned = listOf(bench),
            )
        assertEquals(listOf(bench.id), result.pinned.ids)
        assertEquals(bench.id, result.days.single().exercises.single().trend?.variantId)
    }

    @Test
    fun oldExercisesAreOnlyListedAsRecentWhenThereIsNothingElse() {
        val old = session(200.0, squat to listOf(90.0 to 5))
        val new = session(1.0, bench to listOf(60.0 to 10))
        val variants = listOf(bench, squat)
        assertEquals(listOf(bench.id), overview(variants, listOf(old, new)).recent.ids)
        assertEquals(listOf(squat.id), overview(variants, listOf(old)).recent.ids)
    }

    @Test
    fun atMostSixRecentlyTrainedVariantsAreListedTheLatestFirst() {
        val variants = List(7) { variant("Cable") }
        val sessions = variants.mapIndexed { index, variant ->
            session(index.toDouble(), variant to listOf(20.0 to 10))
        }
        assertEquals(
            variants.take(6).map { it.id },
            overview(variants, sessions.reversed()).recent.ids,
        )
    }

    @Test
    fun aStagnationIsShownOnTheDayItBelongsToAndEverywhereWithoutACurrentDay() {
        val push = day("Push", bench)
        val upper = day("Upper", bench)
        fun flags(stagnatingDayId: UUID?) =
            overview(
                    listOf(bench),
                    listOf(
                        session(1.0, bench to listOf(60.0 to 10), day = push),
                        session(3.0, bench to listOf(60.0 to 10), day = upper),
                    ),
                    days = listOf(push, upper),
                    stagnating =
                        listOf(
                            StagnatingVariant(
                                variantId = bench.id,
                                workingWeight = 60.0,
                                resetWeight = null,
                                sessionsWithoutProgress = 3,
                                trainingDayId = stagnatingDayId,
                            )
                        ),
                )
                .days
                .map { it.exercises.single().isStagnating }
        assertEquals(listOf(false, true), flags(upper.id))
        assertEquals(listOf(true, true), flags(null))
        assertEquals(listOf(true, true), flags(UUID.randomUUID()))
    }
}
