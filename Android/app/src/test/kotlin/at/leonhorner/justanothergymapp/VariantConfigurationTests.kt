package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.EquipmentCatalog
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.data.WeightIncrementForm
import at.leonhorner.justanothergymapp.training.ActiveWorkoutController
import java.io.File
import java.time.Instant
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir

class VariantConfigurationTests {
    private val fixedNow = Instant.ofEpochSecond(1_800_000_000)

    @TempDir lateinit var tempDir: File

    @Test
    fun onlyTheSelectedIncrementModeIsStored() {
        val form =
            WeightIncrementForm(weightStep = 5.0).addEntry().let {
                it.changeEntry(it.entries[0].id, "20")
            }

        assertEquals(5.0, form.weightStep)
        assertNull(form.availableWeights)

        val fixed = form.copy(mode = WeightIncrementForm.Mode.FixedWeights)
        assertNull(fixed.weightStep)
        assertEquals(listOf(20.0), fixed.availableWeights)
    }

    @Test
    fun variantWithBothOpensWithItsFixedWeights() {
        val form = WeightIncrementForm(weightStep = 2.5, availableWeights = listOf(20.0, 25.0))

        assertEquals(WeightIncrementForm.Mode.FixedWeights, form.mode)
        assertEquals(listOf(20.0, 25.0), form.availableWeights)
        assertNull(form.weightStep)
    }

    @Test
    fun fixedWeightsCanBeAddedAndRemovedAndNeedAtLeastOne() {
        val added =
            WeightIncrementForm(weightStep = null, availableWeights = listOf(20.0)).addEntry()
        assertEquals(added, added.addEntry(), "an empty entry is reused")
        assertEquals(listOf(20.0), added.availableWeights, "an empty entry is ignored")

        val filled = added.changeEntry(added.entries[1].id, "22,5")
        assertEquals(listOf(20.0, 22.5), filled.availableWeights)

        val withoutFirst = filled.removeEntry(filled.entries[0].id)
        assertEquals(listOf(22.5), withoutFirst.availableWeights)

        val empty = withoutFirst.removeEntry(withoutFirst.entries[0].id)
        assertFalse(empty.isValid)
        assertTrue(empty.copy(mode = WeightIncrementForm.Mode.Step).isValid)
    }

    @Test
    fun stepMustBePositive() {
        listOf("0", "-2", "abc", "").forEach { text ->
            assertNull(WeightIncrementForm().copy(stepText = text).weightStep, "\"$text\"")
        }
    }

    @Test
    fun customEquipmentTypesHaveNoDuplicatesOrPresets() {
        val used = listOf("Barbell", "Landmine", "landmine ", "", "Belt Squat", "Kabelzug")

        assertEquals(listOf("Belt Squat", "Landmine"), EquipmentCatalog.customTypes(used))
    }

    @Test
    fun typedNamesReuseAPresetOrAnExistingCustomType() {
        assertEquals("Barbell", EquipmentCatalog.resolve(" barbell "))
        assertEquals("Barbell", EquipmentCatalog.resolve("Langhantel"))
        assertEquals(
            "Landmine",
            EquipmentCatalog.resolve("LANDMINE", existing = listOf("Landmine")),
        )
        assertEquals("Sled", EquipmentCatalog.resolve("Sled", existing = listOf("Landmine")))
    }

    @Test
    fun additionsInParenthesesKeepThePresetRecognizable() {
        assertEquals("Machine", EquipmentCatalog.baseType("Machine (Hall 2)"))
        assertEquals("Cable", EquipmentCatalog.baseType("Kabelzug (Pulley) (Hall 2)"))
        assertEquals("Sled", EquipmentCatalog.baseType("Sled (Hall 2)"))
        assertEquals("(Hall 2)", EquipmentCatalog.baseType("(Hall 2)"))
    }

    @Test
    fun machineSettingsAreOfferedOnlyForEquipmentWithSomethingToAdjust() {
        listOf(
                "Machine",
                "Plate Machine",
                "Smith Machine",
                "Cable",
                "Machine (Hall 2)",
                "Kabelzug",
                "Leg Press",
            )
            .forEach { assertTrue(EquipmentCatalog.offersSettings(it), it) }
        listOf(
                "Barbell",
                "Dumbbell",
                "Kettlebell",
                "Pull-Up Bar",
                "Dip Station",
                "Dip Belt",
                "Resistance Band",
                "Bodyweight",
                "Kurzhantel (weit)",
            )
            .forEach { assertFalse(EquipmentCatalog.offersSettings(it), it) }
    }

    @Test
    fun everyPresetHasItsOwnGermanName() {
        val names =
            EquipmentCatalog.presets.map { AppFormatting.localizedEquipment(it, isGerman = true) }

        assertEquals(names.size, names.toSet().size)
        assertEquals(
            "Körpergewicht",
            AppFormatting.localizedEquipment(EquipmentCatalog.BODYWEIGHT, isGerman = true),
        )
    }

    @Test
    fun notificationNamesTheVariantOfTheCurrentExercise() {
        val store =
            GymStore(GymLocalStorage(tempDir), LocalMediaStorage(tempDir), now = { fixedNow })
        val exercise = store.saveExercise(Exercise(name = "Row"))
        store.saveVariant(
            Variant(
                exerciseId = exercise.id,
                gymAvailability = GymAvailability.allGyms,
                equipment = "Landmine",
            )
        )
        val controller = ActiveWorkoutController.startFreeWorkout("Free", null, store)
        controller.addExerciseToSession(exercise.id, store)

        assertEquals("Row · Landmine", controller.currentNotificationSnapshot(store).exerciseName)
        assertNull(store.state.value.variantLabel(null))
    }
}
