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
import java.time.Instant
import java.time.ZoneId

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

    private fun workoutCsv(header: String): String =
        listOf(header, "\"1. Bench Press · Machine · 10 Wdh\"", "#;KG;WDH", "1;40;10").joinToString("\n")

    @Test
    fun readsDateAndDurationFromTheWorkoutTitleLine() {
        val cases = listOf(
            Triple("2026-01-15 8:05 Uhr", "1:15 Std.", "2026-01-15T08:05:00Z" to 4500),
            Triple("2026-01-15 16:30 Uhr", "59 Min.", "2026-01-15T16:30:00Z" to 3540),
            Triple("2026-01-15 8:05", "1 Std.", "2026-01-15T08:05:00Z" to 3600),
            Triple("15.01.2026, 16:30 Uhr", "45 Min.", "2026-01-15T16:30:00Z" to 2700),
        )
        for ((date, duration, expected) in cases) {
            val csv = workoutCsv("\"Push · Tag 1 · Woche 3 · Example Plan\";\"$date\";\"$duration\"")

            val preview = AlphaProgressionImporter.preview(workoutsCSV = csv)

            val session = preview.sessions.single()
            assertEquals(Instant.parse(expected.first), session.startedAt, date)
            assertEquals(expected.second, session.durationSeconds, duration)
            assertEquals(1, session.exercises.size)
            assertTrue(preview.warnings.isEmpty())
        }
    }

    @Test
    fun startsANewSessionForACustomTitleWithDateOnTheSameLine() {
        val csv = workoutCsv("\"Push · Tag 1 · Woche 3 · Example Plan\";\"2026-01-15 8:05 Uhr\";\"1:15 Std.\"") + "\n" +
            workoutCsv("\"Freies Training\";\"2026-01-17 16:30 Uhr\";\"59 Min.\"")

        val sessions = AlphaProgressionImporter.preview(workoutsCSV = csv).sessions

        assertEquals(listOf<Int?>(4500, 3540), sessions.map { it.durationSeconds })
        assertEquals(
            listOf(Instant.parse("2026-01-15T08:05:00Z"), Instant.parse("2026-01-17T16:30:00Z")),
            sessions.map { it.startedAt },
        )
        assertEquals(listOf(1, 1), sessions.map { it.exercises.size })
    }

    @Test
    fun acceptsTheUhrSuffixOnASeparateDateLine() {
        val csv = workoutCsv("\"Push · Tag 1 · Woche 3 · Example Plan\"\n\"2026-01-15 8:05 Uhr\"\n\"1:15 Std.\"")

        val preview = AlphaProgressionImporter.preview(workoutsCSV = csv)

        assertEquals(Instant.parse("2026-01-15T08:05:00Z"), preview.sessions.single().startedAt)
        assertEquals(4500, preview.sessions.single().durationSeconds)
        assertTrue(preview.warnings.isEmpty())
    }

    @Test
    fun warnsWithTheHeaderLineWhenAWorkoutHasNoReadableDate() {
        val fallback = Instant.parse("2027-01-15T08:00:00Z")
        val csv = workoutCsv("\"Push · Tag 1 · Woche 3 · Example Plan\";\"sometime\";\"1:15 Std.\"")

        val preview = AlphaProgressionImporter.preview(workoutsCSV = csv, fallbackDate = fallback)

        assertEquals(fallback, preview.sessions.single().startedAt)
        assertEquals(4500, preview.sessions.single().durationSeconds)
        assertEquals(listOf(1), preview.warnings.map { it.lineNumber })
    }

    @Test
    fun interpretsWorkoutTimesInTheGivenTimeZone() {
        val csv = workoutCsv("\"Push · Tag 1 · Woche 3 · Example Plan\";\"2026-01-15 8:05 Uhr\";\"1:15 Std.\"")

        val preview = AlphaProgressionImporter.preview(workoutsCSV = csv, zone = ZoneId.of("Europe/Vienna"))

        assertEquals(Instant.parse("2026-01-15T07:05:00Z"), preview.sessions.single().startedAt)
    }
}
