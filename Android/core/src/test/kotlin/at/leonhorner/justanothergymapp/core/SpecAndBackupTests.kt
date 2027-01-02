package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.export.AIPlanProposal
import at.leonhorner.justanothergymapp.core.export.BackupCodec
import at.leonhorner.justanothergymapp.core.export.BackupException
import at.leonhorner.justanothergymapp.core.export.ExportFormat
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.Gym
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import java.time.Instant
import java.util.UUID
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class SpecAndBackupTests {
    private val json = Json { ignoreUnknownKeys = true }

    @Test
    fun aBackupThatHoldsOnlyTheFieldsTheSchemaRequiresIsImported() {
        val raw =
            RepoPaths.file("Core/Tests/GymCoreTests/Fixtures/required-fields-only.json").readText()

        val document = BackupCodec.decode(raw)

        val exercise = document.exercises.single()
        assertEquals(Exercise(id = exercise.id, name = "Chest Press"), exercise)
        assertEquals(1, document.gyms.size)
        assertEquals(1, document.variants.size)
        assertEquals(1, document.plans.single().versions.single().days.single().exercises.size)
        assertEquals(1, document.sessions.single().exercises.single().sets.size)
        assertEquals(1, document.bodyWeights.size)
        assertEquals(1, document.plannedWorkouts.single().exercises.size)
    }

    @Test
    fun exportAndProposalSchemaVersionsMatchConstants() {
        val exportSchema =
            json.parseToJsonElement(RepoPaths.file("spec/export.schema.json").readText()).jsonObject
        val exportConst =
            exportSchema["properties"]!!
                .jsonObject["formatVersion"]!!
                .jsonObject["const"]!!
                .jsonPrimitive
                .int
        assertEquals(ExportFormat.CURRENT_VERSION, exportConst)

        val proposalSchema =
            json
                .parseToJsonElement(RepoPaths.file("spec/ai-plan-proposal.schema.json").readText())
                .jsonObject
        val proposalConst =
            proposalSchema["properties"]!!
                .jsonObject["formatVersion"]!!
                .jsonObject["const"]!!
                .jsonPrimitive
                .int
        assertEquals(AIPlanProposal.CURRENT_FORMAT_VERSION, proposalConst)
    }

    @Test
    fun decodesIosBackupFixtureAndMatchesUppercaseUuids() {
        val raw =
            RepoPaths.file("Core/Tests/GymCoreTests/Fixtures/backup_v1_sample.json")
                .readText(Charsets.UTF_8)
        val doc = BackupCodec.decode(raw)
        assertEquals(ExportFormat.CURRENT_VERSION, doc.formatVersion)
        assertFalse(doc.exercises.isEmpty())

        // Re-export and preview against lowercase-normalized UUID snapshot: every item should skip
        // as duplicate.
        val reexported = BackupCodec.export(doc.snapshot, doc.exportedAt)
        val preview = BackupCodec.previewImport(reexported, doc.snapshot)
        assertEquals(0, preview.totalAdditions)
        assertEquals(doc.sessions.size, preview.skippedSessionCount)
    }

    @Test
    fun roundTripsFullSnapshotIncludingAllGymsFreeWorkoutBaseWeightAndSupersetGroup() {
        val now = Instant.parse("2026-12-20T12:00:00Z")
        val gym = Gym(UUID.fromString("11111111-1111-1111-1111-111111111111"), "Downtown")
        val ex =
            Exercise(
                id = UUID.fromString("22222222-2222-2222-2222-222222222222"),
                name = "Assisted Dip",
                primaryMuscles = listOf("Chest", "Triceps"),
            )
        val variant =
            Variant(
                id = UUID.fromString("33333333-3333-3333-3333-333333333333"),
                exerciseId = ex.id,
                gymAvailability = GymAvailability.allGyms,
                gymIds = listOf(gym.id),
                equipment = "Dip Station",
                weightKind = WeightKind.assisted,
                weightStep = 2.5,
                baseWeight = 35.0,
                availableWeights = listOf(20.0, 15.0, 20.0, 10.0),
                settings = "Pin 3",
            )
        val day =
            TrainingDay(
                id = UUID.fromString("44444444-4444-4444-4444-444444444444"),
                name = "Push",
                exercises =
                    listOf(
                        PlanExercise(
                            ex.id,
                            3,
                            RepRange.HYPERTROPHY,
                            restSeconds = 90,
                            supersetGroup = 1,
                        )
                    ),
            )
        val plan =
            Plan(
                id = UUID.fromString("55555555-5555-5555-5555-555555555555"),
                name = "Upper/Lower",
                versions =
                    listOf(
                        PlanVersion(
                            UUID.fromString("66666666-6666-6666-6666-666666666666"),
                            now,
                            "Initial",
                            listOf(day),
                        )
                    ),
            )
        val freeSession =
            WorkoutSession(
                id = UUID.fromString("77777777-7777-7777-7777-777777777777"),
                planVersionId = null,
                trainingDayId = null,
                gymId = gym.id,
                startedAt = now,
                durationSeconds = 1800,
                exercises =
                    listOf(
                        SessionExercise(
                            variantId = variant.id,
                            supersetGroup = 2,
                            note = "Controlled",
                            sets =
                                listOf(
                                    WorkoutSet(SetType.working, weight = 25.0, reps = 10, rir = 2)
                                ),
                        )
                    ),
            )
        val snapshot =
            GymDataSnapshot(
                WeightUnit.kg,
                listOf(gym),
                listOf(ex),
                listOf(variant),
                listOf(plan),
                listOf(freeSession),
            )
        val encoded = BackupCodec.export(snapshot, exportedAt = now)
        val decoded = BackupCodec.decode(encoded)

        assertEquals(snapshot.copy(variants = listOf(variant.normalized())), decoded.snapshot)
        assertTrue(decoded.snapshot.sessions.single().isFreeWorkout)
        assertEquals(listOf(10.0, 15.0, 20.0), decoded.snapshot.variants.single().availableWeights)
        assertEquals(35.0, decoded.snapshot.variants.single().baseWeight)
    }

    @Test
    fun ignoresUnknownFieldsAndDefaultsOmittedGymAvailabilityToSelectedGyms() {
        val raw =
            """
            {
              "formatVersion": 1,
              "exportedAt": "2026-12-20T12:00:00.123Z",
              "weightUnit": "lb",
              "futureField": true,
              "variants": [
                {
                  "id": "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA",
                  "exerciseId": "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB",
                  "equipment": "Barbell",
                  "weightKind": "absolute",
                  "extraVariantProp": "ignore me"
                }
              ]
            }
            """
                .trimIndent()
        val decoded = BackupCodec.decode(raw)
        assertEquals(WeightUnit.lb, decoded.snapshot.weightUnit)
        assertEquals(GymAvailability.selectedGyms, decoded.variants.single().gymAvailability)
    }

    @Test
    fun rejectsMalformedMissingAndUnsupportedVersions() {
        assertThrows(BackupException.InvalidJson::class.java) { BackupCodec.decode("{broken") }
        assertThrows(BackupException.MissingFormatVersion::class.java) {
            BackupCodec.decode("""{"exportedAt":"2026-12-20T12:00:00Z","weightUnit":"kg"}""")
        }
        assertThrows(BackupException.UnsupportedVersion::class.java) {
            BackupCodec.decode(
                """{"formatVersion":99,"exportedAt":"2026-12-20T12:00:00Z","weightUnit":"kg"}"""
            )
        }
    }

    @Test
    fun previewImportMatchesStrictlyByUuidNotByName() {
        val now = Instant.parse("2026-12-20T12:00:00Z")
        val existing = GymDataSnapshot(gyms = listOf(Gym(UUID.randomUUID(), "Home")))
        val incomingDifferentIdSameName =
            GymDataSnapshot(gyms = listOf(Gym(UUID.randomUUID(), "Home")))
        val payload = BackupCodec.export(incomingDifferentIdSameName, now)
        val preview = BackupCodec.previewImport(payload, existing)
        assertEquals(1, preview.addedGyms.size)
        assertEquals(0, preview.skippedGymCount)
    }
}
