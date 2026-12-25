package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.export.BackupCodec
import at.leonhorner.justanothergymapp.core.export.BackupDocument
import at.leonhorner.justanothergymapp.core.model.BodyWeightEntry
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.Gym
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import java.time.Instant
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test

class RepeatedIdTests {
    private val now = Instant.parse("2026-12-20T12:00:00Z")

    @Test
    fun aBackupThatRepeatsIdsIsDecodedWithTheFirstEntryOfEachId() {
        val gym = Gym(name = "First gym")
        val exercise = Exercise(name = "First exercise")
        val variant = Variant(exerciseId = exercise.id, equipment = "Barbell")
        val plan = Plan(name = "First plan")
        val session = WorkoutSession(startedAt = now)
        val bodyWeight = BodyWeightEntry(measuredAt = now, weight = 80.0)
        val document =
            BackupDocument(
                exportedAt = now,
                weightUnit = WeightUnit.kg,
                gyms = listOf(gym, gym.copy(name = "Second gym")),
                exercises = listOf(exercise, exercise.copy(name = "Second exercise")),
                variants = listOf(variant, variant.copy(equipment = "Machine")),
                plans = listOf(plan, plan.copy(name = "Second plan")),
                sessions = listOf(session, session.copy(durationSeconds = 60)),
                bodyWeights = listOf(bodyWeight, bodyWeight.copy(weight = 90.0)),
            )

        val decoded = BackupCodec.decode(BackupCodec.encode(document))

        assertEquals(listOf("First gym"), decoded.gyms.map { it.name })
        assertEquals(listOf("First exercise"), decoded.exercises.map { it.name })
        assertEquals(listOf("Barbell"), decoded.variants.map { it.equipment })
        assertEquals(listOf("First plan"), decoded.plans.map { it.name })
        assertEquals(listOf<Int?>(null), decoded.sessions.map { it.durationSeconds })
        assertEquals(listOf(80.0), decoded.bodyWeights.map { it.weight })
    }

    @Test
    fun theImportPreviewCountsARepeatedIdOnce() {
        val exercise = Exercise(name = "First exercise")
        val document =
            BackupDocument(
                exportedAt = now,
                weightUnit = WeightUnit.kg,
                exercises = listOf(exercise, exercise.copy(name = "Second exercise")),
            )

        val preview = BackupCodec.previewImport(BackupCodec.encode(document), GymDataSnapshot())

        assertEquals(listOf("First exercise"), preview.addedExercises.map { it.name })
        assertEquals(0, preview.skippedExerciseCount)
    }
}
