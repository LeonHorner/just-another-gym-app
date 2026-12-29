package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.export.AIExporter
import at.leonhorner.justanothergymapp.core.export.BackupCodec
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.Gym
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.core.model.adaptingWeightUnitTo
import at.leonhorner.justanothergymapp.core.model.entryUnit
import at.leonhorner.justanothergymapp.core.model.expressedIn
import at.leonhorner.justanothergymapp.core.model.fromKilograms
import at.leonhorner.justanothergymapp.core.model.loadableValue
import at.leonhorner.justanothergymapp.core.model.stepFromKilograms
import at.leonhorner.justanothergymapp.core.model.stepToKilograms
import at.leonhorner.justanothergymapp.core.model.toKilograms
import at.leonhorner.justanothergymapp.core.model.weightUnitForGym
import at.leonhorner.justanothergymapp.core.model.weightUnitForVariant
import at.leonhorner.justanothergymapp.core.progression.ProgressionEngine
import at.leonhorner.justanothergymapp.core.progression.SetTarget
import at.leonhorner.justanothergymapp.core.statistics.StatisticsEngine
import at.leonhorner.justanothergymapp.core.statistics.WorkoutImprovement
import at.leonhorner.justanothergymapp.core.statistics.WorkoutSummaryEngine
import java.time.Instant
import java.util.UUID
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

/** Mirrors `WeightConversionTests.swift`. */
class WeightConversionTests {
    private val start = Instant.parse("2026-12-01T12:00:00Z")
    private val range = RepRange(8, 12)
    private val bench = variant()

    private fun variant(
        kind: WeightKind = WeightKind.absolute,
        step: Double? = 2.5,
        fixed: List<Double>? = null,
        gymIds: List<UUID> = emptyList(),
    ) =
        Variant(
            exerciseId = UUID.randomUUID(),
            gymAvailability =
                if (gymIds.isEmpty()) GymAvailability.allGyms else GymAvailability.selectedGyms,
            gymIds = gymIds,
            equipment = "Machine",
            weightKind = kind,
            weightStep = step,
            availableWeights = fixed,
        )

    private fun pounds(value: Double) = WeightUnit.lb.toKilograms(value)

    private fun sets(weight: Double, vararg reps: Int) = reps.map {
        WorkoutSet(SetType.working, weight = weight, reps = it)
    }

    private fun session(day: Long, sets: List<WorkoutSet>) =
        WorkoutSession(
            startedAt = start.plusSeconds(day * 86_400),
            exercises = listOf(SessionExercise(bench.id, sets = sets)),
        )

    @Test
    fun showsTheSameWeightInTheOtherUnit() {
        assertEquals(
            listOf(176.4, 137.8, 0.0),
            listOf(80.0, 62.5, 0.0).map { WeightUnit.lb.fromKilograms(it) },
        )
        assertEquals(62.5, WeightUnit.kg.fromKilograms(62.5))
        assertEquals(79.38, WeightUnit.kg.fromKilograms(pounds(175.0)))
    }

    @Test
    fun poundsAreRecognizedAndShownExactlyAsEntered() {
        for (quarter in 1..8000) {
            val value = quarter / 4.0
            assertEquals(WeightUnit.lb, WeightUnit.entryUnit(pounds(value)))
            assertEquals(value, WeightUnit.lb.fromKilograms(pounds(value)))
        }
        for (value in listOf(1.25, 1.125, 56.25, 0.1, 102.3, 999.99)) {
            assertEquals(WeightUnit.kg, WeightUnit.entryUnit(value))
        }
    }

    @Test
    fun savingAnUnchangedNumberKeepsTheStoredWeight() {
        assertEquals(80.0, WeightUnit.lb.toKilograms(176.4, replacing = 80.0))
        assertEquals(pounds(180.0), WeightUnit.lb.toKilograms(180.0, replacing = 80.0))
    }

    @Test
    fun stepsMapToTheUsualStepOfTheOtherUnitAndBack() {
        for ((kilograms, inPounds) in listOf(2.5 to 5.0, 1.25 to 2.5, 5.0 to 10.0)) {
            assertEquals(inPounds, WeightUnit.lb.stepFromKilograms(kilograms))
            assertEquals(kilograms, WeightUnit.lb.stepToKilograms(inPounds))
        }
    }

    @Test
    fun fixedWeightOfTheOtherUnitKeepsItsValue() {
        val stack = variant(step = null, fixed = listOf(5.0, 10.0, 15.0))
        assertEquals(listOf(11.0, 22.0, 33.1), stack.expressedIn(WeightUnit.lb).availableWeights)
        assertEquals(10.0, stack.toKilograms(22.0, WeightUnit.lb))
        val suggestion =
            ProgressionEngine.suggestNextSession(
                stack,
                range,
                1,
                listOf(sets(10.0, 12)),
                WeightUnit.lb,
            )
        assertEquals(15.0, suggestion.workingWeight)
    }

    @Test
    fun onlyWeightsOfTheOtherUnitMoveToOneThatCanBeLoaded() {
        assertEquals(175.0, bench.loadableValue(80.0, WeightUnit.lb))
        assertEquals(5.0, bench.loadableValue(1.0, WeightUnit.lb))
        assertEquals(0.0, bench.loadableValue(0.0, WeightUnit.lb))
        assertEquals(81.0, bench.loadableValue(81.0, WeightUnit.kg))
        assertEquals(177.0, bench.loadableValue(pounds(177.0), WeightUnit.lb))
        assertEquals(80.0, bench.loadableValue(pounds(175.0), WeightUnit.kg))
    }

    @Test
    fun gymsAndVariantsFallBackToTheDefaultUnit() {
        val pound = Gym(name = "A", weightUnit = WeightUnit.lb)
        val following = Gym(name = "B")
        val snapshot = GymDataSnapshot(gyms = listOf(pound, following))

        assertEquals(WeightUnit.lb, snapshot.weightUnitForGym(pound.id))
        assertEquals(WeightUnit.kg, snapshot.weightUnitForGym(following.id))
        assertEquals(WeightUnit.kg, snapshot.weightUnitForGym(null))
        assertEquals(
            WeightUnit.lb,
            snapshot.weightUnitForVariant(variant(gymIds = listOf(pound.id))),
        )
        assertEquals(
            WeightUnit.kg,
            snapshot.weightUnitForVariant(variant(gymIds = listOf(pound.id, following.id))),
        )
        assertEquals(WeightUnit.kg, snapshot.weightUnitForVariant(variant()))
    }

    @Test
    fun suggestionsCanBeLoadedInTheUnitOfTheGym() {
        val inPounds =
            ProgressionEngine.suggestNextSession(
                bench,
                range,
                3,
                listOf(sets(80.0, 12, 12, 12)),
                WeightUnit.lb,
            )
        assertEquals(pounds(180.0), inPounds.workingWeight)

        val history = listOf(sets(80.0, 10, 10), sets(pounds(175.0), 10, 10))
        assertEquals(
            80.0,
            ProgressionEngine.suggestNextSession(bench, range, 2, history, WeightUnit.kg)
                .workingWeight,
        )

        val assisted = variant(kind = WeightKind.assisted)
        assertEquals(
            pounds(55.0),
            ProgressionEngine.suggestNextSetWeight(
                assisted,
                range,
                sets(pounds(50.0), 6),
                WeightUnit.lb,
            ),
        )
        assertEquals(
            pounds(105.0),
            ProgressionEngine.suggestWarmUpSet(pounds(175.0), bench, 0, WeightUnit.lb).weight,
        )
    }

    @Test
    fun weightsPerSetCanBeLoadedInPounds() {
        val history = listOf(sets(pounds(180.0), 9) + sets(pounds(165.0), 9))
        assertEquals(
            listOf(pounds(180.0), pounds(165.0)),
            ProgressionEngine.suggestNextSession(bench, range, 2, history, WeightUnit.lb)
                .targetWeights,
        )
        assertEquals(
            listOf(SetTarget(pounds(175.0), 8), SetTarget(pounds(165.0), 10)),
            ProgressionEngine.suggestRemainingSets(
                bench,
                range,
                sets(pounds(180.0), 6),
                listOf(SetTarget(pounds(180.0), 7), SetTarget(pounds(165.0), 10)),
                WeightUnit.lb,
            ),
        )
    }

    @Test
    fun stagnationIsNoticedAcrossUnits() {
        val history = listOf(sets(80.0, 9, 9), sets(pounds(175.0), 9, 9), sets(80.0, 9, 9))
        val suggestion =
            ProgressionEngine.suggestNextSession(bench, range, 2, history, WeightUnit.lb)
        assertTrue(suggestion.isStagnating)
        assertEquals(pounds(155.0), suggestion.resetWeight)
    }

    @Test
    fun stagnationInStatisticsUsesTheUnitOfTheLastWorkout() {
        val sessions = (0L..2L).map { session(it, sets(pounds(100.0), 9)) }
        val result = StatisticsEngine.stagnatingVariants(listOf(bench), sessions).single()
        assertEquals(WeightUnit.lb, result.weightUnit)
        assertEquals(pounds(100.0), result.workingWeight)
        assertEquals(pounds(90.0), result.resetWeight)
    }

    @Test
    fun roundingBetweenUnitsIsNoImprovementButRealProgressIs() {
        val before = session(0, sets(pounds(175.0), 10))
        val same = session(1, sets(80.0, 10))
        val summary =
            WorkoutSummaryEngine.summarize(same, listOf(before, same), listOf(bench), WeightUnit.kg)
        assertEquals(emptyList<WorkoutImprovement>(), summary.exercises.single().improvements)
        assertEquals(800.0, summary.tonnage)

        val heavier = session(2, sets(pounds(180.0), 10))
        val improvements =
            WorkoutSummaryEngine.summarize(
                    heavier,
                    listOf(before, same, heavier),
                    listOf(bench),
                    WeightUnit.lb,
                )
                .exercises
                .single()
                .improvements
        assertTrue(WorkoutImprovement.MoreWeight(pounds(175.0), pounds(180.0)) in improvements)
        assertTrue(WorkoutImprovement.RecordWeight(pounds(180.0)) in improvements)
    }

    private val poundBackup =
        """
        {
          "formatVersion": 1, "exportedAt": "2026-12-20T12:00:00Z", "weightUnit": "lb",
          "gyms": [{"id": "11111111-1111-1111-1111-111111111111", "name": "A"}],
          "variants": [{
            "id": "33333333-3333-3333-3333-333333333333", "exerciseId": "22222222-2222-2222-2222-222222222222",
            "equipment": "Machine", "weightKind": "absolute", "weightStep": 5, "baseWeight": 45
          }],
          "sessions": [{
            "id": "44444444-4444-4444-4444-444444444444", "startedAt": "2026-12-19T12:00:00Z",
            "exercises": [{
              "variantId": "33333333-3333-3333-3333-333333333333",
              "sets": [{"type": "working", "weight": 175, "reps": 8}, {"type": "working", "reps": 8}]
            }]
          }]
        }
        """
            .trimIndent()

    @Test
    fun olderExportInPoundsIsConverted() {
        val snapshot = BackupCodec.decode(poundBackup).snapshot
        assertEquals(WeightUnit.lb, snapshot.weightUnit)
        assertEquals(2.5, snapshot.variants.single().weightStep)
        assertEquals(45.0, WeightUnit.lb.fromKilograms(snapshot.variants.single().baseWeight!!))
        assertEquals(
            listOf(pounds(175.0), null),
            snapshot.sessions.single().exercises.single().sets.map { it.weight },
        )
    }

    @Test
    fun exportStatesKilogramsAndKeepsAllUnits() {
        val snapshot =
            GymDataSnapshot(
                weightUnit = WeightUnit.lb,
                gyms = listOf(Gym(name = "A", weightUnit = WeightUnit.kg), Gym(name = "B")),
                variants = listOf(bench),
                sessions = listOf(session(0, sets(pounds(175.0), 8))),
            )
        val document = BackupCodec.decode(BackupCodec.export(snapshot, start))
        assertEquals(WeightUnit.kg, document.weightUnit)
        assertEquals(snapshot, document.snapshot)
    }

    @Test
    fun importTakesOverTheDefaultUnitOnlyWithoutLoggedWorkouts() {
        fun import(existing: GymDataSnapshot) =
            BackupCodec.decode(poundBackup).snapshot.adaptingWeightUnitTo(existing)

        val empty = import(GymDataSnapshot())
        assertEquals(WeightUnit.lb, empty.weightUnit)
        assertEquals(null, empty.gyms.single().weightUnit)

        val logged = import(GymDataSnapshot(sessions = listOf(WorkoutSession(startedAt = start))))
        assertEquals(WeightUnit.kg, logged.weightUnit)
        assertEquals(WeightUnit.lb, logged.gyms.single().weightUnit)
    }

    @Test
    fun aiExportStatesWeightsInTheDefaultUnit() {
        val press = Exercise(name = "Press")
        val text =
            AIExporter.buildExportText(
                snapshot =
                    GymDataSnapshot(
                        weightUnit = WeightUnit.lb,
                        exercises = listOf(press),
                        variants = listOf(bench.copy(exerciseId = press.id, baseWeight = 20.0)),
                        sessions = listOf(session(0, sets(pounds(175.0), 8))),
                    ),
                now = start.plusSeconds(86_400),
            )
        assertTrue("base 44.1" in text)
        assertTrue("\"weight\":175" in text)
    }

    @Test
    fun variantsKeepFixedWeightsAndBaseWeightsInPounds() {
        val pounds = (1..1000).map { it / 2.0 }
        val stored = pounds.map { WeightUnit.lb.toKilograms(it) }
        val variant =
            Variant(
                    exerciseId = UUID.randomUUID(),
                    equipment = "Stack",
                    baseWeight = stored[88],
                    availableWeights = stored,
                )
                .normalized()
        assertTrue(variant.availableWeights!!.all { WeightUnit.entryUnit(it) == WeightUnit.lb })
        assertEquals(pounds, variant.expressedIn(WeightUnit.lb).availableWeights)
        assertEquals(stored[88], variant.baseWeight!!, 1e-9)
    }

    @Test
    fun theLastSessionIsRepeatedSetBySet() {
        val history =
            listOf(
                sets(70.0, 12),
                listOf(
                    WorkoutSet(SetType.warmUp, 40.0, 8),
                    WorkoutSet(SetType.working, 80.0, 8, rir = 1),
                    WorkoutSet(SetType.working, 75.0, 10),
                ),
                listOf(WorkoutSet(SetType.warmUp, 45.0, 8)),
            )
        fun repeated(plannedSets: Int) =
            ProgressionEngine.repeatLastSession(bench, plannedSets, history, WeightUnit.kg).map {
                it.weight to it.reps
            }

        assertEquals(emptyList<Pair<Double?, Int?>>(), repeated(0))
        assertEquals(listOf(80.0 to 8), repeated(1))
        assertEquals(listOf(80.0 to 8, 75.0 to 10), repeated(2))
        assertEquals(listOf(80.0 to 8, 75.0 to 10, 75.0 to 10), repeated(3))
    }

    @Test
    fun withoutHistoryThereIsNothingToRepeat() {
        assertTrue(
            ProgressionEngine.repeatLastSession(bench, 3, emptyList(), WeightUnit.kg).isEmpty()
        )
    }

    @Test
    fun aRepeatedWeightCanBeLoadedInTheUnitOfTheGym() {
        fun repeated(kilograms: Double) =
            ProgressionEngine.repeatLastSession(
                    bench,
                    1,
                    listOf(sets(kilograms, 8)),
                    WeightUnit.lb,
                )
                .single()
                .weight!!

        assertEquals(pounds(175.0), repeated(80.0), 1e-9)
        assertEquals(pounds(177.5), repeated(pounds(177.5)), 1e-9)
    }
}
