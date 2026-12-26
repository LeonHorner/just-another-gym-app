package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.export.AIExporter
import at.leonhorner.justanothergymapp.core.export.AIPlanChangeKind
import at.leonhorner.justanothergymapp.core.export.AIPlanProposalException
import at.leonhorner.justanothergymapp.core.export.AIPlanProposalValidator
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.Gym
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import java.time.Instant
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class AIExchangeTests {
    @Test
    fun exportIncludesPlanRulesGymsAndFilteredHistory() {
        val now = Instant.parse("2026-12-20T12:00:00Z")
        val gym = Gym(name = "Main Gym")
        val bench = Exercise(name = "Bench Press", primaryMuscles = listOf("Chest"))
        val variant = Variant(exerciseId = bench.id, equipment = "Barbell", settings = "Pin 4")
        val version =
            PlanVersion(
                createdAt = now.minusSeconds(86_400),
                days =
                    listOf(
                        TrainingDay(
                            name = "Push",
                            exercises = listOf(PlanExercise(bench.id, 3, RepRange.HYPERTROPHY, 90)),
                        )
                    ),
            )
        val plan = Plan(name = "PPL", versions = listOf(version))
        val recent =
            WorkoutSession(
                startedAt = now.minusSeconds(7 * 86_400),
                exercises =
                    listOf(
                        SessionExercise(
                            variant.id,
                            sets = listOf(WorkoutSet(SetType.working, 80.0, 10, rir = 2)),
                        )
                    ),
            )
        val old =
            WorkoutSession(
                startedAt = now.minusSeconds(120 * 86_400),
                exercises =
                    listOf(
                        SessionExercise(
                            variant.id,
                            sets = listOf(WorkoutSet(SetType.working, 60.0, 10)),
                        )
                    ),
            )
        val snapshot =
            GymDataSnapshot(
                WeightUnit.kg,
                listOf(gym),
                listOf(bench),
                listOf(variant),
                listOf(plan),
                listOf(recent, old),
            )
        val text =
            AIExporter.buildExportText(
                snapshot,
                plan,
                now,
                historyWeeks = 8,
                userRequest = "Focus on chest",
            )

        assertTrue(text.contains("Main Gym"))
        assertTrue(text.contains("Bench Press"))
        assertTrue(text.contains("80.0"))
        assertTrue(!text.contains("60.0"))
        assertTrue(text.contains("Focus on chest"))
    }

    @Test
    fun validatorParsesCodeFencesDiffsChangesAndAppliesNewVersion() {
        val now = Instant.parse("2026-12-20T12:00:00Z")
        val bench = Exercise(name = "Bench Press")
        val current =
            PlanVersion(
                createdAt = now.minusSeconds(86_400),
                days =
                    listOf(
                        TrainingDay(
                            name = "Push",
                            exercises = listOf(PlanExercise(bench.id, 3, RepRange.HYPERTROPHY, 90)),
                        )
                    ),
            )
        val raw =
            """
            ```json
            {"formatVersion":1,"summary":"Add lateral raises","days":[{"name":"Push","exercises":[{"exerciseName":"Bench Press","sets":4,"repMin":6,"repMax":10,"restSeconds":120,"supersetGroup":null,"note":null,"reason":"Strength focus"},{"exerciseName":"Lateral Raise","sets":3,"repMin":12,"repMax":15,"restSeconds":60,"supersetGroup":null,"note":null,"reason":"Shoulder volume"}]}]}
            ```
            """
                .trimIndent()
        val proposal = AIPlanProposalValidator.parseAndValidate(raw)
        val diff = AIPlanProposalValidator.diff(proposal, current, listOf(bench))
        assertTrue(diff.hasChanges)
        val pushChanges = diff.days.single().changes
        assertEquals(
            AIPlanChangeKind.modified,
            pushChanges.first { it.exerciseName == "Bench Press" }.kind,
        )
        assertEquals(
            AIPlanChangeKind.added,
            pushChanges.first { it.exerciseName == "Lateral Raise" }.kind,
        )

        val applied = AIPlanProposalValidator.apply(proposal, current, listOf(bench), now)
        assertEquals("Add lateral raises", applied.planVersion.reason)
        assertEquals(listOf("Lateral Raise"), applied.newExercises.map { it.name })
    }

    @Test
    fun validatorRejectsMalformedAndInvalidProposals() {
        assertThrows(AIPlanProposalException.InvalidJson::class.java) {
            AIPlanProposalValidator.parseAndValidate("{nope")
        }
        assertThrows(AIPlanProposalException.UnsupportedFormatVersion::class.java) {
            AIPlanProposalValidator.parseAndValidate(
                """{"formatVersion":2,"summary":"x","days":[]}"""
            )
        }
        assertThrows(AIPlanProposalException.InvalidRepRange::class.java) {
            AIPlanProposalValidator.parseAndValidate(
                """{"formatVersion":1,"summary":"x","days":[{"name":"D","exercises":[{"exerciseName":"E","sets":3,"repMin":12,"repMax":8,"reason":"r"}]}]}"""
            )
        }
        assertThrows(AIPlanProposalException.MissingReason::class.java) {
            AIPlanProposalValidator.parseAndValidate(
                """{"formatVersion":1,"summary":"x","days":[{"name":"D","exercises":[{"exerciseName":"E","sets":3,"repMin":8,"repMax":12,"reason":" "}]}]}"""
            )
        }
    }
}
