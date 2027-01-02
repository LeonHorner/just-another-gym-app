package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.export.BackupCodec
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.ExerciseInstructions
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.LocalizedCopy
import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.PlannedWorkout
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.StandardExerciseCatalog
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import java.time.Instant
import java.util.UUID
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class StandardExercisesTests {
    private val catalog = StandardExerciseCatalog.bundled

    private fun entry(name: String) = catalog.exercises.single { it.name.en == name }

    private fun seeded(vararg entries: StandardExerciseCatalog.Entry, german: Boolean = false) =
        GymDataSnapshot(
            exercises = entries.map { it.exercise(german) },
            variants = entries.flatMap { entry -> entry.variants.map { it.variant(entry.id) } },
        )

    @Test
    fun idsAreUniqueAndNamesIdentifyExactlyOneExercise() {
        val ids =
            catalog.exercises.map { it.id } +
                catalog.exercises.flatMap { it.variants }.map { it.id }
        assertEquals(ids.size, ids.toSet().size)

        val owners =
            catalog.exercises.flatMap { entry -> entry.allNames.map { it.lowercase() to entry.id } }
        val ambiguous =
            owners.groupBy({ it.first }, { it.second }).filterValues { it.toSet().size > 1 }
        assertTrue(ambiguous.isEmpty(), "Used twice: ${ambiguous.keys}")
    }

    @Test
    fun everyVariantHasSetupAndExecutionInBothLanguages() {
        assertTrue(catalog.exercises.isNotEmpty())
        catalog.exercises.forEach { entry ->
            assertTrue(entry.variants.isNotEmpty())
            assertEquals(entry.variants.size, entry.variants.map { it.equipment }.toSet().size)
            val copies =
                listOf(entry.name, entry.description) +
                    entry.variants.flatMap { listOf(it.setup, it.execution) }
            assertTrue(copies.all { it.en.isNotBlank() && it.de.isNotBlank() }, entry.name.en)
        }
    }

    @Test
    fun newLibraryReceivesEverythingExceptWhatWasOfferedBefore() {
        val bench = entry("Bench Press")
        assertEquals(catalog.exercises, catalog.missingEntries(GymDataSnapshot()))
        assertEquals(
            catalog.exercises - bench,
            catalog.missingEntries(GymDataSnapshot(), setOf(bench.id)),
        )
    }

    @Test
    fun ownExercisesWithAKnownNameAreNotDuplicated() {
        val expected = catalog.exercises - entry("Bench Press")
        listOf("bankdrücken ", "Bankdrücken (Langhantel)", "Bench Press (Paused)", "Brustpresse")
            .forEach { name ->
                val snapshot = GymDataSnapshot(exercises = listOf(Exercise(name = name)))
                assertEquals(expected, catalog.missingEntries(snapshot), name)
            }
    }

    @Test
    fun instructionsFollowTheVariantAndDisappearOnceItsEquipmentChanges() {
        val bench = entry("Bench Press")
        val barbell = bench.variants.single { it.equipment == "Barbell" }
        val variant = barbell.variant(bench.id)

        assertEquals(barbell.setup, catalog.instructions(variant, "Renamed", "Barbell")?.setup)
        assertNull(catalog.instructions(variant, "Renamed", "Kettlebell"))
    }

    @Test
    fun ownExercisesGetInstructionsByNameWithoutMixingUpAssistedMachines() {
        val assisted = entry("Dip").variants.single { it.weightKind == WeightKind.assisted }
        val own =
            Variant(
                exerciseId = UUID.randomUUID(),
                equipment = "Maschine",
                weightKind = WeightKind.assisted,
            )

        assertEquals(assisted.setup, catalog.instructions(own, "Dips", "Machine")?.setup)
        assertNull(
            catalog.instructions(own.copy(weightKind = WeightKind.absolute), "Dips", "Machine")
        )
        assertNull(catalog.instructions(own, "Something else", "Machine"))
    }

    @Test
    fun ownTextsReplaceTheStandardOnesOneByOne() {
        val bench = entry("Bench Press")
        val barbell = bench.variants.single { it.equipment == "Barbell" }
        val variant = barbell.variant(bench.id).copy(setup = "Haken 7")

        val shown = catalog.instructions(variant, "", "Barbell")
        assertEquals(LocalizedCopy("Haken 7", "Haken 7"), shown?.setup)
        assertEquals(barbell.execution, shown?.execution)
        assertEquals(barbell.setup, catalog.standardInstructions(variant, "", "Barbell")?.setup)
    }

    @Test
    fun variantsWithoutAStandardTextCanHaveOwnInstructions() {
        val own =
            Variant(
                exerciseId = UUID.randomUUID(),
                equipment = "Sled",
                setup = " ",
                execution = "Push",
            )
        val shown = catalog.instructions(own, "Sled Push", "Sled")
        assertEquals("", shown?.setup?.en)
        assertEquals("Push", shown?.execution?.en)
    }

    @Test
    fun emptyOrUnchangedTextIsNotStoredAsAnOwnText() {
        val standard = LocalizedCopy(en = "Set the seat.", de = "Stell den Sitz ein.")
        assertNull(ExerciseInstructions.ownText(" \n", standard))
        assertNull(ExerciseInstructions.ownText("Set the seat.", standard))
        assertNull(ExerciseInstructions.ownText("Stell den Sitz ein.\n", standard))
        assertEquals("Seat 4", ExerciseInstructions.ownText(" Seat 4 ", standard))
    }

    @Test
    fun ownInstructionsSurviveABackupAndProtectTheVariantFromBeingReplaced() {
        val original = seeded(entry("Bench Press"), german = true)
        val edited =
            original.copy(
                variants =
                    original.variants.mapIndexed { index, it ->
                        if (index == 0) it.copy(setup = "Haken 7") else it
                    }
            )

        val json = BackupCodec.export(edited, Instant.EPOCH)
        assertEquals(edited.variants, BackupCodec.decode(json).variants)
        assertEquals(edited, catalog.importBase(edited, original))
    }

    @Test
    fun untouchedStandardExercisesSwitchToTheOtherLanguageAndBack() {
        catalog.exercises.forEach { entry ->
            val german = entry.exercise(german = true)
            val english = entry.exercise(german = false)
            assertEquals(english, catalog.localized(german, german = false))
            assertEquals(german, catalog.localized(english, german = true))
            assertEquals(german, catalog.localized(german, german = true))
        }
    }

    @Test
    fun languageSwitchKeepsTheTextsTheUserChanged() {
        val bench = entry("Bench Press")
        val renamed = bench.exercise(german = true).copy(name = "Meine Bank")
        assertEquals(
            renamed.copy(description = bench.description.en),
            catalog.localized(renamed, german = false),
        )

        val englishName = bench.exercise(german = true).copy(name = bench.name.en)
        assertEquals(englishName, catalog.localized(englishName, german = true))

        val own = Exercise(name = bench.name.de)
        assertEquals(own, catalog.localized(own, german = false))
    }

    @Test
    fun backupInTheOtherLanguageDoesNotReplaceUntouchedStandardExercises() {
        val bench = entry("Bench Press")
        val existing = seeded(bench, german = false)
        assertEquals(existing, catalog.importBase(existing, seeded(bench, german = true)))
    }

    @Test
    fun backupReplacesUntouchedStandardExercisesAndVariants() {
        val bench = entry("Bench Press")
        val existing = seeded(bench, german = true)
        val incoming =
            existing.copy(
                exercises = existing.exercises.map { it.copy(name = "Meine Bank") },
                variants =
                    existing.variants.mapIndexed { index, it ->
                        if (index == 0) it.copy(settings = "Seat 4") else it
                    },
            )

        val preview =
            BackupCodec.previewImport(
                BackupCodec.export(incoming, Instant.EPOCH),
                existing,
                catalog,
            )

        assertEquals(listOf("Meine Bank"), preview.addedExercises.map { it.name })
        assertEquals(listOf("Seat 4"), preview.addedVariants.map { it.settings })
        assertEquals(bench.variants.size - 1, preview.skippedVariantCount)
    }

    @Test
    fun backupNeverReplacesWhatTheUserChangedOrAttachedMediaTo() {
        val original = seeded(entry("Bench Press"))
        val existing =
            original.copy(
                exercises = original.exercises.map { it.copy(description = "Own notes") },
                variants =
                    original.variants.mapIndexed { index, it ->
                        if (index == 0) it.copy(weightStep = 1.0) else it
                    },
            )
        val incoming =
            original.copy(
                exercises = original.exercises.map { it.copy(name = "Other") },
                variants = original.variants.take(2).map { it.copy(settings = "Seat 4") },
            )

        assertEquals(
            existing,
            catalog.importBase(existing, incoming, setOf(existing.variants[1].id)),
        )
    }

    @Test
    fun importedOwnExerciseReplacesTheUnusedStandardExerciseWithTheSameName() {
        val squat = entry("Squat")
        val incoming =
            GymDataSnapshot(exercises = listOf(Exercise(name = "Bankdrücken (Langhantel)")))

        assertEquals(
            seeded(squat),
            catalog.importBase(seeded(entry("Bench Press"), squat), incoming),
        )
    }

    @Test
    fun standardExercisesUsedInAPlanOrSessionStay() {
        val bench = entry("Bench Press")
        val incoming = GymDataSnapshot(exercises = listOf(Exercise(name = "Bankdrücken")))
        val day =
            TrainingDay(
                name = "Push",
                exercises = listOf(PlanExercise(bench.id, 3, RepRange(8, 12))),
            )
        val planned =
            seeded(bench)
                .copy(
                    plans =
                        listOf(
                            Plan(
                                name = "Plan",
                                versions =
                                    listOf(
                                        PlanVersion(createdAt = Instant.EPOCH, days = listOf(day))
                                    ),
                            )
                        )
                )
        val logged =
            seeded(bench)
                .copy(
                    sessions =
                        listOf(
                            WorkoutSession(
                                startedAt = Instant.EPOCH,
                                exercises =
                                    listOf(SessionExercise(variantId = bench.variants[0].id)),
                            )
                        )
                )

        val plannedOnItsOwn =
            seeded(bench)
                .copy(
                    plannedWorkouts =
                        listOf(
                            PlannedWorkout(
                                name = "Hotel",
                                exercises =
                                    listOf(
                                        PlanExercise(
                                            exerciseId = bench.id,
                                            sets = 3,
                                            repRange = RepRange.HYPERTROPHY,
                                        )
                                    ),
                                createdAt = Instant.EPOCH,
                            )
                        )
                )

        assertEquals(plannedOnItsOwn, catalog.importBase(plannedOnItsOwn, incoming))
        assertEquals(planned, catalog.importBase(planned, incoming))
        assertEquals(logged, catalog.importBase(logged, incoming))
    }
}
