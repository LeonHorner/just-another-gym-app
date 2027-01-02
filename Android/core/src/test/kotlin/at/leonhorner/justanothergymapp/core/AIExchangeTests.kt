package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.export.AIExporter
import at.leonhorner.justanothergymapp.core.export.AIPlanChangeKind
import at.leonhorner.justanothergymapp.core.export.AIPlanProposal
import at.leonhorner.justanothergymapp.core.export.AIPlanProposalDay
import at.leonhorner.justanothergymapp.core.export.AIPlanProposalException
import at.leonhorner.justanothergymapp.core.export.AIPlanProposalExercise
import at.leonhorner.justanothergymapp.core.export.AIPlanProposalValidator
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.Gym
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.core.model.PlanCycle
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
    fun exportNamesTheOwnRestOfAPlanEntryAndOtherwiseTheDefaultOfItsExercise() {
        val now = Instant.parse("2026-12-20T12:00:00Z")
        val exercise = Exercise(name = "Bench Press", defaultRestSeconds = 150)
        val entries =
            listOf(null, 60).map { PlanExercise(exercise.id, 3, RepRange.HYPERTROPHY, it) }
        val day = TrainingDay(name = "Push", exercises = entries)
        val plan =
            Plan(
                name = "Push",
                versions = listOf(PlanVersion(createdAt = now, days = listOf(day))),
            )

        val text =
            AIExporter.buildExportText(
                GymDataSnapshot(exercises = listOf(exercise), plans = listOf(plan)),
                plan,
                now,
            )

        assertTrue(text.contains("1. Bench Press: 3×8-12, default rest 150s"))
        assertTrue(text.contains("2. Bench Press: 3×8-12, rest 60s"))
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

    /** A proposal with the same exercise on every day. The names may repeat. */
    private fun proposal(days: List<String>) =
        AIPlanProposal(
            summary = "New order",
            days =
                days.map { name ->
                    AIPlanProposalDay(
                        name,
                        listOf(AIPlanProposalExercise("Squat", 3, 6, 10, reason = "Strength")),
                    )
                },
        )

    @Test
    fun `an applied proposal keeps the identity of days with the same name, in their order`() {
        val now = Instant.parse("2026-12-20T12:00:00Z")
        val current =
            PlanVersion(
                createdAt = now,
                days =
                    listOf("Push", "Pull", "Full Body", "Full Body").map { TrainingDay(name = it) },
            )
        val expectedOrigins =
            mapOf(
                // As in the diff, case and outer spaces do not matter.
                listOf("Pull", " push ") to listOf(1, 0),
                listOf("Push", "Legs") to listOf(0, -1),
                listOf("Full Body", "Full Body", "Full Body") to listOf(2, 3, -1),
            )

        for ((proposed, expected) in expectedOrigins) {
            val days =
                AIPlanProposalValidator.apply(proposal(proposed), current, emptyList(), now)
                    .planVersion
                    .days

            assertEquals(
                expected,
                days.map { day -> current.days.indexOfFirst { it.id == day.id } },
                "origins of $proposed",
            )
            assertEquals(proposed.size, days.map { it.id }.toSet().size)
        }
    }

    @Test
    fun `accepting a proposal keeps the cycle and its trained days`() {
        val now = Instant.parse("2026-12-20T12:00:00Z")
        val days = listOf("Push", "Pull").map { TrainingDay(name = it) }
        val version = PlanVersion(createdAt = now, days = days)
        val sessions =
            listOf(0, 1, 0).mapIndexed { offset, dayIndex ->
                WorkoutSession(
                    planVersionId = version.id,
                    trainingDayId = days[dayIndex].id,
                    startedAt = now.plusSeconds((offset + 1) * 86_400L),
                )
            }
        val applied =
            AIPlanProposalValidator.apply(
                    proposal(listOf("Push", "Pull", "Legs")),
                    version,
                    emptyList(),
                    now.plusSeconds(4 * 86_400L),
                )
                .planVersion

        val status =
            PlanCycle.status(Plan(name = "Split", versions = listOf(version, applied)), sessions)!!

        assertEquals(2, status.number)
        assertEquals(setOf(days[0].id), status.trainedDayIds)
        assertEquals("Pull", status.nextDay.name)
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
