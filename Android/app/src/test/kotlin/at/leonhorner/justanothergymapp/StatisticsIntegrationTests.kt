package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.core.statistics.StatisticsEngine
import at.leonhorner.justanothergymapp.core.statistics.StatisticsPeriod
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import java.io.File
import java.time.Instant
import java.time.ZoneId
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNotNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir

class StatisticsIntegrationTests {
    private val fixedNow = Instant.parse("2026-12-22T12:00:00Z")
    private val utc = ZoneId.of("UTC")

    @Test
    fun computesFrequencyVolumeProgressRecordsAndStagnationWithoutMutatingHistory(
        @TempDir tempDir: File
    ) {
        val store =
            GymStore(
                storage = GymLocalStorage(tempDir),
                mediaStorage = LocalMediaStorage(tempDir),
                now = { fixedNow },
            )

        val ex =
            store.saveExercise(
                Exercise(
                    name = "Bench Press",
                    primaryMuscles = listOf("Chest"),
                    secondaryMuscles = listOf("Triceps"),
                )
            )
        val variant =
            store.saveVariant(
                Variant(
                    exerciseId = ex.id,
                    gymAvailability = GymAvailability.allGyms,
                    equipment = "Barbell",
                    weightKind = WeightKind.absolute,
                    weightStep = 2.5,
                )
            )
        val pushDay =
            TrainingDay(
                name = "Push",
                exercises =
                    listOf(PlanExercise(exerciseId = ex.id, sets = 3, repRange = RepRange(8, 10))),
            )
        val plan =
            store.createPlan(
                "Upper",
                PlanVersion(createdAt = fixedNow.minusSeconds(86_400 * 30), days = listOf(pushDay)),
            )

        // Three flat sessions at 80 kg x 8, 8, 8 -> triggers stagnation
        listOf(10L, 6L, 2L).forEach { daysAgo ->
            store.saveSession(
                WorkoutSession(
                    planVersionId = plan.latestVersion!!.id,
                    trainingDayId = pushDay.id,
                    startedAt = fixedNow.minusSeconds(daysAgo * 86_400),
                    durationSeconds = 2700,
                    exercises =
                        listOf(
                            SessionExercise(
                                variantId = variant.id,
                                sets =
                                    listOf(
                                        WorkoutSet(SetType.warmUp, 40.0, 10),
                                        WorkoutSet(SetType.working, 80.0, 8),
                                        WorkoutSet(SetType.working, 80.0, 8),
                                        WorkoutSet(SetType.working, 80.0, 8),
                                    ),
                            )
                        ),
                )
            )
        }

        val snap = store.state.value.snapshot

        val freq =
            StatisticsEngine.frequency(
                snap.sessions,
                plan.latestVersion,
                fixedNow,
                utc,
                StatisticsPeriod.twelveWeeks,
            )
        assertEquals(3, freq.totalSessionsInWindow)
        assertEquals(2, freq.daysSinceTrainingDay.single().daysSinceLastSession)

        val volumes =
            StatisticsEngine.muscleVolume(
                snap.sessions,
                snap.variants,
                snap.exercises,
                StatisticsPeriod.fourWeeks,
                fixedNow,
                utc,
            )
        val chest = volumes.first { it.muscle == "Chest" }
        val triceps = volumes.first { it.muscle == "Triceps" }
        // 3 sessions * 3 working sets / 4 weeks = 2.25 primary, 1.125 secondary (warm-up excluded)
        assertEquals(2.25, chest.workingSets, 0.001)
        assertEquals(1.125, triceps.workingSets, 0.001)

        val progress = StatisticsEngine.progress(variant.id, snap.sessions)
        assertEquals(3, progress.size)
        assertEquals(80.0, progress.last().topSetWeight)
        assertEquals(8, progress.last().topSetReps)

        val records = StatisticsEngine.records(variant.id, snap.sessions)
        assertNotNull(records)
        assertEquals(80.0, records!!.bestWeight)
        assertEquals(8, records.bestWeightReps)

        val stagnating = StatisticsEngine.stagnatingVariants(snap.variants, snap.sessions)
        assertEquals(1, stagnating.size)
        assertEquals(variant.id, stagnating.single().variantId)

        // Appending a manual reset note updates variant settings while leaving sessions untouched
        val resetNote = "Manual reset suggested: 72.5 kg"
        store.saveVariant(variant.copy(settings = resetNote))
        assertEquals(resetNote, store.state.value.snapshot.variants.single().settings)
        assertEquals(3, store.state.value.snapshot.sessions.size)
        assertTrue(
            StatisticsEngine.stagnatingVariants(
                    store.state.value.snapshot.variants,
                    store.state.value.snapshot.sessions,
                )
                .isNotEmpty()
        )
    }
}
