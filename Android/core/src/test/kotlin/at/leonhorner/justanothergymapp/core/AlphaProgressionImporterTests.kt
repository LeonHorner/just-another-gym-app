package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.importing.AlphaProgressionImporter
import at.leonhorner.justanothergymapp.core.importing.CSVFileKind
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.WeightKind
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNotNull
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import java.nio.charset.Charset

class AlphaProgressionImporterTests {
    @Test
    fun parsesAllFourWeightSyntaxesAndGermanDurations() {
        assertEquals(WeightKind.absolute to 60.5, AlphaProgressionImporter.parseWeight("60,5"))
        assertEquals(WeightKind.added to 67.5, AlphaProgressionImporter.parseWeight("+67,5"))
        assertEquals(WeightKind.assisted to 25.0, AlphaProgressionImporter.parseWeight("-25"))
        assertEquals(WeightKind.bodyweight to 0.0, AlphaProgressionImporter.parseWeight("+0"))

        assertEquals(6360, AlphaProgressionImporter.parseDurationSeconds("1:46 Std."))
        assertEquals(3540, AlphaProgressionImporter.parseDurationSeconds("59 Min."))
        assertEquals(3600, AlphaProgressionImporter.parseDurationSeconds("1 Std."))
    }

    @Test
    fun decodesUtf8BomUtf16AndLatin1WithoutCjkCorruption() {
        val sample = "3 Sätze\n10 Wdh"
        val utf8Bom = byteArrayOf(0xEF.toByte(), 0xBB.toByte(), 0xBF.toByte()) + sample.toByteArray(Charsets.UTF_8)
        assertEquals(sample, AlphaProgressionImporter.decodeCSVData(utf8Bom))

        val utf16Le = byteArrayOf(0xFF.toByte(), 0xFE.toByte()) + sample.toByteArray(Charsets.UTF_16LE)
        assertEquals(sample, AlphaProgressionImporter.decodeCSVData(utf16Le))

        val latin1 = sample.toByteArray(Charset.forName("windows-1252"))
        assertEquals(sample, AlphaProgressionImporter.decodeCSVData(latin1))
    }

    @Test
    fun loadsSyntheticFixturesAndProposesWarmUpsUnassigned() {
        val plans = RepoPaths.file("Core/Tests/GymCoreTests/Fixtures/alpha_plans.csv").readText(Charsets.UTF_8)
        val workouts = RepoPaths.file("Core/Tests/GymCoreTests/Fixtures/alpha_workouts.csv").readText(Charsets.UTF_8)
        val custom = RepoPaths.file("Core/Tests/GymCoreTests/Fixtures/alpha_custom_exercises.csv").readText(Charsets.UTF_8)

        assertEquals(CSVFileKind.plans, AlphaProgressionImporter.detectFileKind(plans))
        assertEquals(CSVFileKind.workouts, AlphaProgressionImporter.detectFileKind(workouts))
        assertEquals(CSVFileKind.customExercises, AlphaProgressionImporter.detectFileKind(custom))
        assertNull(AlphaProgressionImporter.detectFileKind("random unrecognized text"))

        val preview = AlphaProgressionImporter.preview(plans, workouts, custom)
        assertFalse(preview.plans.isEmpty())
        assertFalse(preview.sessions.isEmpty())
        assertFalse(preview.exercises.isEmpty())
        assertTrue(preview.variants.all { it.gymAvailability == GymAvailability.selectedGyms && it.gymIds.isEmpty() })

        val finalized = AlphaProgressionImporter.finalizeImport(preview, preview.proposedWarmUps.map { it.key }.toSet())
        if (preview.proposedWarmUps.isNotEmpty()) {
            assertTrue(finalized.sessions.any { s -> s.exercises.any { e -> e.sets.any { it.type == SetType.warmUp } } })
        }
    }

    @Test
    fun handlesFlexibleHeadersCommaDatesUnnamedDaysRepRangesRirAndBodyweight() {
        val workouts = """
            Push Session
            2026-11-15, 18:30
            1:05 Std.
            1. Pull-Up · Pull-Up Bar
            #;KG;WDH;RIR
            1;;10;2
            2;+15;8;1
        """.trimIndent()
        val plans = """
            Upper Lower;2026-11-01
            Tag 1
            1. Bench Press · Barbell
            3 Sätze
            8-12 Wdh
        """.trimIndent()

        assertEquals(CSVFileKind.workouts, AlphaProgressionImporter.detectFileKind(workouts))
        assertEquals(CSVFileKind.plans, AlphaProgressionImporter.detectFileKind(plans))

        val preview = AlphaProgressionImporter.preview(plansCSV = plans, workoutsCSV = workouts)
        assertEquals(1, preview.plans.size)
        assertEquals("Tag 1", preview.plans.single().versions.single().days.single().name)
        assertEquals(8, preview.plans.single().versions.single().days.single().exercises.single().repRange.min)
        assertEquals(12, preview.plans.single().versions.single().days.single().exercises.single().repRange.max)

        val session = preview.sessions.single()
        assertEquals(3900, session.durationSeconds)
        val sets = session.exercises.single().sets
        assertEquals(2, sets.size)
        assertNull(sets[0].weight)
        assertEquals(2, sets[0].rir)
        assertEquals(15.0, sets[1].weight)
        assertEquals(1, sets[1].rir)
        assertNotNull(preview.variants.firstOrNull { it.equipment == "Pull-Up Bar" })
    }
}
