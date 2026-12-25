package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.core.statistics.WorkoutImprovement
import at.leonhorner.justanothergymapp.core.statistics.WorkoutSummaryEngine
import java.time.Duration
import java.time.Instant
import java.util.UUID
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class WorkoutSummaryTests {
    private val start = Instant.parse("2027-01-15T08:00:00Z")
    private val variant =
        Variant(exerciseId = UUID.randomUUID(), equipment = "Machine", weightStep = 2.5)

    private fun sets(vararg values: Pair<Double?, Int>) = values.map {
        WorkoutSet(type = SetType.working, weight = it.first, reps = it.second)
    }

    private fun session(day: Long, sets: List<WorkoutSet>) =
        WorkoutSession(
            startedAt = start.plus(Duration.ofDays(day)),
            durationSeconds = 3600,
            exercises = listOf(SessionExercise(variantId = variant.id, sets = sets)),
        )

    /** Improvements of the last entry over all entries before it. */
    private fun improvements(
        vararg history: List<WorkoutSet>,
        kind: WeightKind = WeightKind.absolute,
    ): List<WorkoutImprovement> {
        val sessions = history.mapIndexed { index, sets -> session(index.toLong(), sets) }
        return WorkoutSummaryEngine.summarize(
                sessions.last(),
                sessions,
                listOf(variant.copy(weightKind = kind)),
            )
            .exercises
            .single()
            .improvements
    }

    @Test
    fun countsWorkingSetsAndTonnageWithoutWarmUpsAndAssistance() {
        val assisted =
            Variant(
                exerciseId = UUID.randomUUID(),
                equipment = "Assisted Dip Machine",
                weightKind = WeightKind.assisted,
            )
        val workout =
            WorkoutSession(
                startedAt = start,
                durationSeconds = 2700,
                exercises =
                    listOf(
                        SessionExercise(
                            variantId = variant.id,
                            sets =
                                listOf(
                                    WorkoutSet(type = SetType.warmUp, weight = 30.0, reps = 10)
                                ) + sets(60.0 to 10, 62.5 to 8),
                        ),
                        SessionExercise(variantId = assisted.id, sets = sets(25.0 to 10)),
                    ),
            )

        val summary =
            WorkoutSummaryEngine.summarize(workout, listOf(workout), listOf(variant, assisted))

        assertEquals(2700, summary.durationSeconds)
        assertEquals(3, summary.workingSetCount)
        assertEquals(1100.0, summary.tonnage)
        assertEquals(listOf(variant.id, assisted.id), summary.exercises.map { it.variantId })
        assertEquals(0, summary.improvedExerciseCount)
    }

    @Test
    fun firstSessionHasNoImprovementsAndNoRecords() {
        val summary =
            WorkoutSummaryEngine.summarize(
                session(0, sets(60.0 to 10)),
                emptyList(),
                listOf(variant),
            )

        assertFalse(summary.exercises.single().hasPreviousSession)
        assertTrue(summary.exercises.single().improvements.isEmpty())
    }

    @Test
    fun heavierTopSetIsAnImprovementAndARecordOnlyAboveTheOldBest() {
        assertEquals(
            listOf(
                WorkoutImprovement.MoreWeight(60.0, 62.5),
                WorkoutImprovement.RecordWeight(62.5),
            ),
            improvements(sets(60.0 to 12), sets(62.5 to 8)),
        )
        assertEquals(
            listOf(WorkoutImprovement.MoreWeight(60.0, 62.5)),
            improvements(sets(80.0 to 10), sets(60.0 to 10), sets(62.5 to 8)),
        )
    }

    @Test
    fun moreRepsAreSummedOverTheSetsBothSessionsHave() {
        val older = sets(80.0 to 10)
        assertEquals(
            listOf(WorkoutImprovement.MoreReps(2)),
            improvements(
                older,
                sets(60.0 to 10, 60.0 to 9, 60.0 to 8),
                sets(60.0 to 10, 60.0 to 10, 60.0 to 9),
            ),
        )
        assertTrue(improvements(older, sets(60.0 to 10), sets(60.0 to 10, 60.0 to 9)).isEmpty())
        assertTrue(
            improvements(older, sets(60.0 to 10, 60.0 to 9), sets(60.0 to 11, 60.0 to 8)).isEmpty()
        )
    }

    @Test
    fun higherEstimatedMaximumIsARecord() {
        assertEquals(
            listOf(WorkoutImprovement.MoreReps(2), WorkoutImprovement.RecordEstimated1RM(84.0)),
            improvements(sets(60.0 to 10), sets(60.0 to 12)),
        )
    }

    @Test
    fun declineIsNoImprovement() {
        assertTrue(improvements(sets(60.0 to 10), sets(57.5 to 10)).isEmpty())
        assertTrue(improvements(sets(60.0 to 10), sets(60.0 to 9)).isEmpty())
    }

    @Test
    fun lessAssistanceIsAnImprovement() {
        assertEquals(
            listOf(
                WorkoutImprovement.MoreWeight(25.0, 22.5),
                WorkoutImprovement.RecordWeight(22.5),
            ),
            improvements(sets(25.0 to 10), sets(22.5 to 8), kind = WeightKind.assisted),
        )
        assertTrue(
            improvements(sets(22.5 to 10), sets(25.0 to 10), kind = WeightKind.assisted).isEmpty()
        )
    }

    @Test
    fun bodyweightComparesRepetitionsOnly() {
        assertEquals(
            listOf(WorkoutImprovement.MoreReps(1), WorkoutImprovement.RecordReps(9)),
            improvements(
                sets(null to 8, null to 7),
                sets(null to 9, null to 7),
                kind = WeightKind.bodyweight,
            ),
        )
    }

    @Test
    fun laterSessionsAreIgnored() {
        val workout = session(1, sets(62.5 to 8))
        val sessions = listOf(session(2, sets(90.0 to 10)), workout, session(0, sets(60.0 to 8)))

        val improvements =
            WorkoutSummaryEngine.summarize(workout, sessions, listOf(variant))
                .exercises
                .single()
                .improvements

        assertTrue(improvements.contains(WorkoutImprovement.MoreWeight(60.0, 62.5)))
        assertTrue(improvements.contains(WorkoutImprovement.RecordWeight(62.5)))
    }
}
