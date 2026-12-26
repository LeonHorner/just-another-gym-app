package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.export.BackupCodec
import at.leonhorner.justanothergymapp.core.model.BodyWeightEntry
import at.leonhorner.justanothergymapp.core.model.BodyWeightLog
import at.leonhorner.justanothergymapp.core.model.BodyWeightPeriod
import at.leonhorner.justanothergymapp.core.model.BodyWeightSource
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WorkoutEnergyEstimate
import at.leonhorner.justanothergymapp.core.model.WorkoutEnergyEstimator
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import java.time.Duration
import java.time.Instant
import java.util.UUID
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Test
import org.junit.jupiter.params.ParameterizedTest
import org.junit.jupiter.params.provider.CsvSource

class BodyWeightTests {
    private val now = Instant.parse("2026-12-24T08:00:00Z")

    private fun entry(daysAgo: Long, weight: Double) =
        BodyWeightEntry(measuredAt = now.minus(Duration.ofDays(daysAgo)), weight = weight)

    @Test
    fun latestIsTheNewestEntryRegardlessOfTheOrder() {
        val entries = listOf(entry(3, 80.0), entry(1, 79.0), entry(7, 81.0))
        assertEquals(79.0, BodyWeightLog.latest(entries)?.weight)
        assertNull(BodyWeightLog.latest(emptyList()))
    }

    @Test
    fun periodIncludesItsFirstMomentAndSortsOldestFirst() {
        val entries = listOf(entry(0, 78.0), entry(28, 80.0), entry(29, 81.0))
        assertEquals(
            listOf(80.0, 78.0),
            BodyWeightLog.entries(entries, BodyWeightPeriod.FOUR_WEEKS, now).map { it.weight },
        )
        assertEquals(3, BodyWeightLog.entries(entries, BodyWeightPeriod.ALL, now).size)
    }

    @Test
    fun changeNeedsTwoEntriesInThePeriod() {
        val entries = listOf(entry(0, 78.0), entry(28, 80.5), entry(100, 90.0))
        assertEquals(-2.5, BodyWeightLog.change(entries, BodyWeightPeriod.TWELVE_WEEKS, now))
        assertNull(BodyWeightLog.change(entries.take(1), BodyWeightPeriod.ALL, now))
    }

    @Test
    fun workoutUsesTheWeightMeasuredClosestToItsEnd() {
        val entries = listOf(entry(10, 80.0), entry(5, 79.0), entry(1, 78.0))
        fun weight(daysAgo: Long) =
            BodyWeightLog.entryForWorkout(now.minus(Duration.ofDays(daysAgo)), entries)?.weight
        assertEquals(listOf(79.0, 79.0, 78.0, 80.0), listOf(5L, 4L, 2L, 20L).map(::weight))
        assertNull(BodyWeightLog.entryForWorkout(now, emptyList()))
    }

    @ParameterizedTest
    @CsvSource("0, false", "30, false", "31, true")
    fun anEstimateNamesABodyWeightThatIsMoreThanThirtyDaysAway(daysAgo: Long, isOutdated: Boolean) {
        val weight = entry(daysAgo, 80.0)
        fun estimate(vararg entries: BodyWeightEntry) =
            WorkoutEnergyEstimator.estimate(workout(0, 15), entries.toList())

        assertEquals(WorkoutEnergyEstimate(200, weight, isOutdated), estimate(weight))
        assertNull(estimate())
        // A weight logged right after the workout replaces the old one.
        val new = BodyWeightEntry(measuredAt = now.plusSeconds(60), weight = 60.0)
        assertEquals(if (daysAgo == 0L) weight else new, estimate(weight, new)?.bodyWeight)
    }

    @ParameterizedTest
    @CsvSource(
        "3600, 80, 200",
        "2700, 80, 150",
        "3600, 20, 50",
        "3600, 500, 1250",
        "3599, 78.2, 195",
    )
    fun estimatesActiveCaloriesFromDurationAndBodyWeight(
        seconds: Int,
        weight: Double,
        expected: Int,
    ) {
        assertEquals(expected, WorkoutEnergyEstimator.activeKilocalories(seconds, 15, weight))
    }

    @ParameterizedTest
    @CsvSource(
        "15, 1800, 100",
        "15, 3240, 180",
        "15, 3600, 200",
        "15, 3960, 200",
        "15, 36000, 200",
        "1, 3600, 13",
        "0, 3600,",
    )
    fun countsAtMostFourMinutesPerSetOverTheWholeWorkout(sets: Int, seconds: Int, expected: Int?) {
        assertEquals(expected, WorkoutEnergyEstimator.activeKilocalories(seconds, sets, 80.0))
    }

    @Test
    fun warmUpSetsAndTheSetsOfAllExercisesCountForTheLongestTime() {
        val session = workout(warmUpSets = 1, workingSets = 2, exercises = 2)
        val weights = listOf(entry(0, 80.0))
        assertEquals(80, WorkoutEnergyEstimator.estimate(session, weights)?.kilocalories)
    }

    /** A workout of one hour that ends now. */
    private fun workout(warmUpSets: Int, workingSets: Int, exercises: Int = 1): WorkoutSession {
        val sets =
            List(warmUpSets) { WorkoutSet(SetType.warmUp) } +
                List(workingSets) { WorkoutSet(SetType.working) }
        return WorkoutSession(
            startedAt = now.minusSeconds(3600),
            durationSeconds = 3600,
            exercises = List(exercises) { SessionExercise(UUID.randomUUID(), sets = sets) },
        )
    }

    @Test
    fun estimatesNothingWithoutUsableDurationOrBodyWeight() {
        assertNull(WorkoutEnergyEstimator.activeKilocalories(null, 15, 80.0))
        assertNull(WorkoutEnergyEstimator.activeKilocalories(0, 15, 80.0))
        assertNull(WorkoutEnergyEstimator.activeKilocalories(-1, 15, 80.0))
        assertNull(WorkoutEnergyEstimator.activeKilocalories(3600, 15, 19.9))
        assertNull(WorkoutEnergyEstimator.activeKilocalories(3600, 15, 500.1))
        assertNull(WorkoutEnergyEstimator.activeKilocalories(1, 15, 20.0))
    }

    @ParameterizedTest
    @CsvSource(
        "absolute,60,",
        "bodyweight,,80",
        "added,20,100",
        "added,,80",
        "assisted,25,55",
        "assisted,90,0",
    )
    fun totalLoadContainsTheBodyOnlyWhereItIsMoved(
        kind: WeightKind,
        logged: Double?,
        expected: Double?,
    ) {
        assertEquals(expected, BodyWeightLog.totalLoad(kind, logged, bodyWeight = 80.0))
    }

    @Test
    fun backupKeepsBodyWeightsAndMergesThemById() {
        val own = entry(1, 78.2)
        val fromHealth = entry(2, 78.5).copy(source = BodyWeightSource.health)
        val json = BackupCodec.export(GymDataSnapshot(bodyWeights = listOf(own, fromHealth)), now)
        assertEquals(listOf(own, fromHealth), BackupCodec.decode(json).snapshot.bodyWeights)

        val existing = GymDataSnapshot(bodyWeights = listOf(own.copy(weight = 70.0)))
        val preview = BackupCodec.previewImport(json, existing)
        assertEquals(listOf(fromHealth), preview.addedBodyWeights)
        assertEquals(1, preview.totalAdditions)
        assertEquals(1, preview.totalSkipped)
        assertEquals(
            listOf(70.0, 78.5),
            BackupCodec.applyImport(preview, existing).bodyWeights.map { it.weight },
        )
    }

    @Test
    fun convertsBodyWeightsOfABackupInPounds() {
        val id = UUID.fromString("66666666-6666-6666-6666-666666666666")
        val decoded =
            BackupCodec.decode(
                """{"formatVersion":1,"exportedAt":"2026-12-24T08:00:00Z","weightUnit":"lb",
            "bodyWeights":[{"id":"$id","measuredAt":"2026-12-24T07:00:00Z","weight":100}]}"""
            )
        assertEquals(45.359237, decoded.bodyWeights.single().weight, 1e-9)
    }
}
