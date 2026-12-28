package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.core.model.PlanCycle
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.VariantResolver
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightMath
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.core.model.workingSetHistory
import at.leonhorner.justanothergymapp.core.progression.ProgressionEngine
import at.leonhorner.justanothergymapp.core.progression.ProgressionOptions
import at.leonhorner.justanothergymapp.core.statistics.StatisticsEngine
import at.leonhorner.justanothergymapp.core.statistics.StatisticsPeriod
import java.time.Instant
import java.time.ZoneOffset
import java.util.UUID
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class DomainAndStatisticsTests {
    @Test
    fun weightMathRoundingAndAssistedBounds() {
        assertEquals(60.0, WeightMath.roundToNearest(61.25, step = 2.5, availableWeights = null))
        assertEquals(
            20.0,
            WeightMath.roundToNearest(22.5, step = null, availableWeights = listOf(20.0, 25.0)),
        )
        assertEquals(
            0.0,
            WeightMath.nextLoadWeight(
                0.0,
                WeightKind.assisted,
                step = 5.0,
                availableWeights = null,
            ),
        )
        assertNull(
            WeightMath.nextLoadWeight(
                10.0,
                WeightKind.bodyweight,
                step = 2.5,
                availableWeights = null,
            )
        )
    }

    @Test
    fun aWeightIsUnusuallyHighOnlyFarAboveTheReference() {
        assertTrue(WeightMath.isUnusuallyHigh(8082.5, 80.0))
        assertEquals(
            listOf(false, true),
            listOf(160.0, 160.5).map { WeightMath.isUnusuallyHigh(it, 80.0) },
        )
        // Doubling a small weight is normal.
        assertEquals(
            listOf(false, true),
            listOf(25.0, 25.5).map { WeightMath.isUnusuallyHigh(it, 5.0) },
        )
        assertEquals(
            listOf(false, true),
            listOf(500.0, 501.0).map { WeightMath.isUnusuallyHigh(it, null) },
        )
        assertEquals(
            listOf(false, true),
            listOf(500.0, 501.0).map { WeightMath.isUnusuallyHigh(it, 0.0) },
        )
    }

    @Test
    fun machineLoadBreakdownAssistedAbsoluteAndAdded() {
        val exId = UUID.randomUUID()
        val assisted =
            Variant(
                exerciseId = exId,
                equipment = "Dip Station",
                weightKind = WeightKind.assisted,
                baseWeight = 35.0,
            )
        val assistedBreakdown = assisted.machineLoadBreakdown(25.0)!!
        assertEquals(
            Variant.MachineLoadBreakdown.Kind.assistedMachineSetting,
            assistedBreakdown.kind,
        )
        assertEquals(60.0, assistedBreakdown.value)

        val legPress =
            Variant(
                exerciseId = exId,
                equipment = "Leg Press",
                weightKind = WeightKind.absolute,
                baseWeight = 40.0,
            )
        val plateBreakdown = legPress.machineLoadBreakdown(100.0)!!
        assertEquals(Variant.MachineLoadBreakdown.Kind.additionalPlates, plateBreakdown.kind)
        assertEquals(60.0, plateBreakdown.value)

        val added =
            Variant(
                exerciseId = exId,
                equipment = "Belt",
                weightKind = WeightKind.added,
                baseWeight = 5.0,
            )
        val addedBreakdown = added.machineLoadBreakdown(15.0)!!
        assertEquals(Variant.MachineLoadBreakdown.Kind.totalAddedWithBase, addedBreakdown.kind)
        assertEquals(20.0, addedBreakdown.value)
    }

    @Test
    fun variantResolverHandlesAllGymsSelectedGymsAndNilGym() {
        val exId = UUID.randomUUID()
        val gymA = UUID.randomUUID()
        val gymB = UUID.randomUUID()
        val universal =
            Variant(
                exerciseId = exId,
                gymAvailability = GymAvailability.allGyms,
                equipment = "Dumbbell",
            )
        val machineA =
            Variant(
                exerciseId = exId,
                gymAvailability = GymAvailability.selectedGyms,
                gymIds = listOf(gymA),
                equipment = "Machine A",
            )
        val unassigned =
            Variant(
                exerciseId = exId,
                gymAvailability = GymAvailability.selectedGyms,
                gymIds = emptyList(),
                equipment = "Imported",
            )
        val all = listOf(universal, machineA, unassigned)

        assertEquals(listOf(universal, machineA), VariantResolver.matchingVariants(exId, gymA, all))
        assertEquals(listOf(universal), VariantResolver.matchingVariants(exId, gymB, all))
        assertEquals(all, VariantResolver.matchingVariants(exId, null, all))
        assertEquals(
            listOf(machineA, unassigned),
            VariantResolver.adoptableVariants(exId, gymB, all),
        )
    }

    @Test
    fun stagnationIsJudgedPerCurrentTrainingDay() {
        val variant = Variant(exerciseId = UUID.randomUUID(), equipment = "Bar", weightStep = 2.5)
        val push = UUID.randomUUID()
        val legs = UUID.randomUUID()
        fun session(day: UUID?, at: Long, weight: Double, reps: Int) =
            WorkoutSession(
                trainingDayId = day,
                startedAt = Instant.ofEpochSecond(at),
                exercises =
                    listOf(
                        SessionExercise(
                            variantId = variant.id,
                            sets = listOf(WorkoutSet(SetType.working, weight, reps)),
                        )
                    ),
            )
        fun flagged(sessions: List<WorkoutSession>, vararg days: UUID) =
            StatisticsEngine.stagnatingVariants(
                    listOf(variant),
                    sessions,
                    days.map { TrainingDay(id = it, name = "Day") },
                )
                .map { it.trainingDayId to it.workingWeight }
        // Flat on push days, better every time on leg days in between.
        val mixed =
            (0L..2L).flatMap {
                listOf(
                    session(push, it * 10, 80.0, 8),
                    session(legs, it * 10 + 5, 60.0, 8 + it.toInt()),
                )
            }

        assertEquals(listOf(push to 80.0), flagged(mixed, push, legs))
        // Days that are no longer planned do not count, except for the last one trained.
        assertEquals(emptyList<Any>(), flagged(mixed, legs))
        assertEquals(emptyList<Any>(), flagged(mixed))
        assertEquals(listOf(push to 80.0), flagged(mixed.dropLast(1), UUID.randomUUID()))
        // Three flat sessions spread over two days are no stagnation on either.
        val spread =
            listOf(session(push, 1, 80.0, 8), session(legs, 2, 80.0, 8), session(push, 3, 80.0, 8))
        assertEquals(emptyList<Any>(), flagged(spread, push, legs))
        val free = (1L..3L).map { session(null, it, 50.0, 8) }
        assertEquals(listOf(null to 50.0), flagged(free, push))
    }

    @Test
    fun aHeavierStartIsNoStagnationUnlessItIsTurnedOff() {
        val variant = Variant(exerciseId = UUID.randomUUID(), equipment = "Bar", weightStep = 2.5)
        val day = UUID.randomUUID()
        val sets =
            listOf(WorkoutSet(SetType.working, 50.0, 12), WorkoutSet(SetType.working, 60.0, 10))
        val sessions =
            (1L..3L).map {
                WorkoutSession(
                    trainingDayId = day,
                    startedAt = Instant.ofEpochSecond(it),
                    exercises = listOf(SessionExercise(variantId = variant.id, sets = sets)),
                )
            }
        val planned = PlanExercise(variant.exerciseId, 2, RepRange(8, 12))
        val days = listOf(TrainingDay(id = day, name = "Push", exercises = listOf(planned)))
        fun flagged(startsAtBestSet: Boolean) =
            StatisticsEngine.stagnatingVariants(
                    listOf(variant),
                    sessions,
                    days,
                    ProgressionOptions(startsAtBestSet),
                )
                .map { it.workingWeight }

        assertEquals(emptyList<Double>(), flagged(startsAtBestSet = true))
        assertEquals(listOf(50.0), flagged(startsAtBestSet = false))
    }

    @Test
    fun theRepetitionRangeOfTheDayDecidesAboutTheKindOfReset() {
        val variant = Variant(exerciseId = UUID.randomUUID(), equipment = "Bar", weightStep = 5.0)
        val day = UUID.randomUUID()
        val sessions =
            (1L..3L).map {
                WorkoutSession(
                    trainingDayId = day,
                    startedAt = Instant.ofEpochSecond(it),
                    exercises =
                        listOf(
                            SessionExercise(
                                variantId = variant.id,
                                sets = listOf(WorkoutSet(SetType.working, 60.0, 10)),
                            )
                        ),
                )
            }
        fun reset(range: RepRange?): Pair<List<Int>?, Double?>? {
            val planned = listOfNotNull(range?.let { PlanExercise(variant.exerciseId, 1, it) })
            val days = listOf(TrainingDay(id = day, name = "Push", exercises = planned))
            return StatisticsEngine.stagnatingVariants(listOf(variant), sessions, days)
                .singleOrNull()
                ?.let { it.resetReps to it.resetWeight }
        }

        assertEquals(listOf(9) to null, reset(RepRange(8, 11)))
        assertEquals(null to 55.0, reset(RepRange(10, 15)))
        assertEquals(null to 55.0, reset(null))
        // At the upper end the workout suggests an increase.
        assertEquals(null, reset(RepRange(8, 10)))
    }

    @Test
    fun theHistoryComesFromTheSameTrainingDayOtherwiseFromAllSessions() {
        val variant = UUID.randomUUID()
        val push = UUID.randomUUID()
        val legs = UUID.randomUUID()
        fun exercise(vararg sets: Pair<SetType, Int>, id: UUID = variant) =
            SessionExercise(
                variantId = id,
                sets = sets.map { WorkoutSet(it.first, 50.0, it.second) },
            )
        fun session(day: UUID?, at: Long, vararg exercises: SessionExercise) =
            WorkoutSession(
                trainingDayId = day,
                startedAt = Instant.ofEpochSecond(at),
                exercises = exercises.toList(),
            )
        fun reps(day: UUID?, sessions: List<WorkoutSession>) =
            sessions.workingSetHistory(variant, day).map { sets -> sets.map { it.reps } }
        // Not in the order of their dates.
        val history =
            listOf(
                session(null, 400, exercise(SetType.working to 4)),
                session(push, 200, exercise(SetType.working to 2)),
                session(push, 100, exercise(SetType.working to 1)),
                session(legs, 300, exercise(SetType.working to 3)),
            )

        assertEquals(listOf(listOf(1), listOf(2)), reps(push, history))
        assertEquals(listOf(listOf(3)), reps(legs, history))
        assertEquals(
            listOf(listOf(1), listOf(2), listOf(3), listOf(4)),
            reps(UUID.randomUUID(), history),
        )
        assertEquals(listOf(listOf(1), listOf(2), listOf(3), listOf(4)), reps(null, history))
        assertEquals(emptyList<List<Int>>(), reps(push, emptyList()))

        val withoutWorkingSets =
            listOf(
                session(push, 500, exercise(SetType.warmUp to 5)),
                session(push, 600, exercise(SetType.working to 6, id = UUID.randomUUID())),
            )
        assertEquals(listOf(listOf(1), listOf(2)), reps(push, history + withoutWorkingSets))
        assertEquals(emptyList<List<Int>>(), reps(push, withoutWorkingSets))

        val twice =
            session(
                push,
                700,
                exercise(SetType.warmUp to 9, SetType.working to 7),
                exercise(SetType.working to 8),
            )
        assertEquals(listOf(listOf(1), listOf(2), listOf(7, 8)), reps(push, history + twice))
    }

    @Test
    fun preferredVariantIsTheLastOneTrainedOnTheSameDayThenTheLastOneTrainedAtAll() {
        val exId = UUID.randomUUID()
        val gym = UUID.randomUUID()
        val push = UUID.randomUUID()
        val barbell =
            Variant(
                exerciseId = exId,
                gymAvailability = GymAvailability.allGyms,
                equipment = "Barbell",
            )
        val dumbbell =
            Variant(
                exerciseId = exId,
                gymAvailability = GymAvailability.allGyms,
                equipment = "Dumbbell",
            )
        val machine =
            Variant(
                exerciseId = exId,
                gymAvailability = GymAvailability.selectedGyms,
                gymIds = listOf(gym),
                equipment = "Machine",
            )
        val all = listOf(barbell, dumbbell, machine)
        fun session(
            variant: Variant,
            day: UUID?,
            at: Long,
            sets: List<WorkoutSet> = listOf(WorkoutSet(SetType.working, reps = 8)),
        ) =
            WorkoutSession(
                trainingDayId = day,
                startedAt = Instant.ofEpochSecond(at),
                exercises = listOf(SessionExercise(variantId = variant.id, sets = sets)),
            )
        fun preferred(inGym: UUID?, day: UUID?, sessions: List<WorkoutSession>) =
            VariantResolver.preferredVariant(exId, inGym, day, all, sessions)
        val history =
            listOf(
                session(barbell, null, 300),
                session(dumbbell, push, 200),
                session(machine, push, 100),
            )

        assertEquals(dumbbell, preferred(gym, push, history))
        assertEquals(barbell, preferred(gym, UUID.randomUUID(), history))
        assertEquals(barbell, preferred(gym, null, history))
        assertEquals(barbell, preferred(UUID.randomUUID(), null, listOf(session(machine, null, 1))))
        assertEquals(machine, preferred(gym, null, listOf(session(dumbbell, null, 1, emptyList()))))
        assertEquals(machine, preferred(gym, null, emptyList()))
        assertEquals(barbell, preferred(null, null, emptyList()))
    }

    @Test
    fun warmUpSuggestion() {
        val v = Variant(exerciseId = UUID.randomUUID(), equipment = "Barbell", weightStep = 2.5)
        val wu1 = ProgressionEngine.suggestWarmUpSet(100.0, v, existingWarmUpCount = 0)
        val wu2 = ProgressionEngine.suggestWarmUpSet(100.0, v, existingWarmUpCount = 1)
        assertEquals(60.0 to 8, wu1.weight to wu1.reps)
        assertEquals(75.0 to 5, wu2.weight to wu2.reps)
    }

    @Test
    fun restAfterWarmUpIsAtMostOneMinuteAndNeverLongerThanTheRestOfTheExercise() {
        val rests = listOf(180, 60, 45, 0).map(ProgressionEngine::restSecondsAfterWarmUp)
        assertEquals(listOf(60, 60, 45, 0), rests)
    }

    @Test
    fun planCycleIgnoresFreeWorkouts() {
        val now = Instant.parse("2026-12-20T12:00:00Z")
        val d1 =
            TrainingDay(
                name = "Push",
                exercises = listOf(PlanExercise(UUID.randomUUID(), 3, RepRange.HYPERTROPHY)),
            )
        val d2 =
            TrainingDay(
                name = "Pull",
                exercises = listOf(PlanExercise(UUID.randomUUID(), 3, RepRange.HYPERTROPHY)),
            )
        val version = PlanVersion(createdAt = now, days = listOf(d1, d2))

        val sessions =
            listOf(
                WorkoutSession(
                    planVersionId = version.id,
                    trainingDayId = d1.id,
                    startedAt = now.minusSeconds(172_800),
                ),
                WorkoutSession(
                    planVersionId = null,
                    trainingDayId = null,
                    startedAt = now.minusSeconds(86_400),
                ),
            )
        assertEquals(
            d2,
            PlanCycle.status(Plan(name = "", versions = listOf(version)), sessions)?.nextDay,
        )
    }

    @Test
    fun statisticsVolumeProgressRecordsFrequencyAndStagnation() {
        val now = Instant.parse("2026-12-20T12:00:00Z")
        val ex =
            Exercise(
                name = "Bench Press",
                primaryMuscles = listOf("Chest"),
                secondaryMuscles = listOf("Triceps"),
            )
        val variant = Variant(exerciseId = ex.id, equipment = "Barbell", weightStep = 2.5)
        val day = TrainingDay(name = "Push")
        val version = PlanVersion(createdAt = now.minusSeconds(2_500_000), days = listOf(day))

        val flatSets =
            listOf(
                WorkoutSet(SetType.working, weight = 80.0, reps = 8),
                WorkoutSet(SetType.warmUp, weight = 40.0, reps = 8),
            )
        val s1 =
            WorkoutSession(
                planVersionId = version.id,
                trainingDayId = day.id,
                startedAt = now.minusSeconds(5 * 86_400),
                exercises = listOf(SessionExercise(variant.id, sets = flatSets)),
            )
        val s2 =
            WorkoutSession(
                planVersionId = version.id,
                trainingDayId = day.id,
                startedAt = now.minusSeconds(3 * 86_400),
                exercises = listOf(SessionExercise(variant.id, sets = flatSets)),
            )
        val s3 =
            WorkoutSession(
                startedAt = now.minusSeconds(1 * 86_400),
                exercises = listOf(SessionExercise(variant.id, sets = flatSets)),
            )
        val sessions = listOf(s1, s2, s3)

        assertEquals(80.0, StatisticsEngine.estimated1RM(80.0, 1))
        assertEquals(101.3333, StatisticsEngine.estimated1RM(80.0, 8), 1e-3)

        val volume =
            StatisticsEngine.muscleVolume(
                sessions,
                listOf(variant),
                listOf(ex),
                StatisticsPeriod.week,
                now,
                ZoneOffset.UTC,
            )
        assertEquals(3.0, volume.first { it.muscle == "Chest" }.workingSets)
        assertEquals(1.5, volume.first { it.muscle == "Triceps" }.workingSets)

        val recs = StatisticsEngine.records(variant.id, sessions)!!
        assertEquals(80.0, recs.bestWeight)
        assertEquals(8, recs.bestWeightReps)

        val freq =
            StatisticsEngine.frequency(
                sessions,
                version,
                now,
                ZoneOffset.UTC,
                StatisticsPeriod.week,
            )
        assertEquals(3, freq.totalSessionsInWindow)
        assertEquals(3, freq.daysSinceTrainingDay.single().daysSinceLastSession)

        val stagnating = StatisticsEngine.stagnatingVariants(listOf(variant), sessions)
        assertEquals(1, stagnating.size)
        assertEquals(72.5, stagnating.single().resetWeight)
        assertTrue(
            StatisticsEngine.muscleVolume(
                    emptyList(),
                    emptyList(),
                    emptyList(),
                    StatisticsPeriod.week,
                    now,
                    ZoneOffset.UTC,
                )
                .isEmpty()
        )
    }
}
