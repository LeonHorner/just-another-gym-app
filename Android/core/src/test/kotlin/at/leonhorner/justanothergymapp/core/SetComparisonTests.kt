package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.core.statistics.SetComparison
import at.leonhorner.justanothergymapp.core.statistics.StatisticsEngine
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Test

class SetComparisonTests {
    private fun set(weight: Double?, reps: Int?, type: SetType = SetType.working) =
        WorkoutSet(type = type, weight = weight, reps = reps)

    private fun result(
        set: WorkoutSet,
        previous: WorkoutSet,
        kind: WeightKind = WeightKind.absolute,
    ) = StatisticsEngine.compareSets(set, previous, kind)?.result

    @Test
    fun estimated10RMIsTheWeightForTenRepetitions() {
        val expected =
            listOf(
                Triple(60.0, 10, 60.0),
                Triple(60.0, 12, 63.0),
                Triple(62.5, 9, 60.9375),
                Triple(100.0, 1, 75.0),
            )
        for ((weight, reps, tenRM) in expected) {
            assertEquals(
                tenRM,
                StatisticsEngine.estimated10RM(set(weight, reps), WeightKind.absolute)!!,
                1e-9,
            )
        }
    }

    @Test
    fun estimated10RMNeedsAnAbsoluteWeightAndRepetitions() {
        assertNull(StatisticsEngine.estimated10RM(set(0.0, 10), WeightKind.absolute))
        assertNull(StatisticsEngine.estimated10RM(set(null, 10), WeightKind.absolute))
        assertNull(StatisticsEngine.estimated10RM(set(60.0, 0), WeightKind.absolute))
        assertNull(StatisticsEngine.estimated10RM(set(60.0, null), WeightKind.absolute))
        for (kind in listOf(WeightKind.added, WeightKind.assisted, WeightKind.bodyweight)) {
            assertNull(StatisticsEngine.estimated10RM(set(10.0, 10), kind))
        }
    }

    @Test
    fun estimated10RMIgnoresWarmUpSets() {
        assertNull(
            StatisticsEngine.estimated10RM(set(40.0, 8, SetType.warmUp), WeightKind.absolute)
        )
    }

    @Test
    fun equivalentRepsAreTheNearestWholeNumber() {
        // Weight and repetitions of the previous set, new weight, matching repetitions.
        val expected =
            listOf(
                listOf(60.0, 12.0, 62.5) to 10, // 10.3
                listOf(60.0, 10.0, 65.0) to 7, // 6.9
                listOf(60.0, 12.0, 55.0) to 16, // 15.8
                listOf(60.0, 12.0, 60.0) to 12,
                listOf(100.0, 1.0, 100.0) to 1,
                listOf(100.0, 1.0, 95.0) to 2, // 1.6
                listOf(50.0, 5.0, 80.0) to 0,
            )
        for ((input, reps) in expected) {
            assertEquals(
                reps,
                StatisticsEngine.equivalentReps(input[0], input[1].toInt(), input[2]),
                "$input",
            )
        }
        assertNull(StatisticsEngine.equivalentReps(0.0, 10, 60.0))
        assertNull(StatisticsEngine.equivalentReps(60.0, 0, 60.0))
        assertNull(StatisticsEngine.equivalentReps(60.0, 10, 0.0))
    }

    @Test
    fun setWithAnotherWeightIsComparedByItsEquivalentReps() {
        val previous = set(60.0, 12)
        assertEquals(SetComparison.Result.Lower, result(set(62.5, 9), previous))
        assertEquals(SetComparison.Result.Equal, result(set(62.5, 10), previous))
        assertEquals(SetComparison.Result.Better, result(set(62.5, 11), previous))
        assertEquals(
            1.0625,
            StatisticsEngine.compareSets(set(62.5, 11), previous, WeightKind.absolute)!!
                .tenRMDifference!!,
            1e-9,
        )
    }

    @Test
    fun setWithTheSameWeightIsComparedByRepetitions() {
        for (kind in WeightKind.entries) {
            val weight = if (kind == WeightKind.bodyweight) null else 10.0
            assertEquals(SetComparison.Result.Lower, result(set(weight, 7), set(weight, 8), kind))
            assertEquals(SetComparison.Result.Equal, result(set(weight, 8), set(weight, 8), kind))
            assertEquals(SetComparison.Result.Better, result(set(weight, 9), set(weight, 8), kind))
        }
        val comparison =
            StatisticsEngine.compareSets(set(null, 9), set(null, 7), WeightKind.bodyweight)!!
        assertEquals(2, comparison.repsDifference)
        assertNull(comparison.tenRMDifference)
    }

    @Test
    fun oneRepetitionAtTheSameWeightIsEqual() {
        assertEquals(SetComparison.Result.Equal, result(set(100.0, 1), set(100.0, 1)))
        assertEquals(SetComparison.Result.Better, result(set(100.0, 2), set(100.0, 1)))
    }

    @Test
    fun anyRepetitionIsBetterWhenTheWeightIsMuchHeavier() {
        assertEquals(SetComparison.Result.Better, result(set(80.0, 1), set(50.0, 5)))
    }

    @Test
    fun setsThatCannotBeComparedHaveNoResult() {
        assertNull(result(set(12.5, 8), set(10.0, 8), WeightKind.added))
        assertNull(result(set(60.0, 8), set(0.0, 8)))
        assertNull(result(set(60.0, null), set(60.0, 8)))
        assertNull(result(set(60.0, 8), set(60.0, null)))
        assertNull(result(set(null, 8), set(60.0, 8)))
        assertNull(result(set(60.0, 8, SetType.warmUp), set(60.0, 8)))
    }
}
