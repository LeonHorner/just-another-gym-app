package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.core.model.Plate
import at.leonhorner.justanothergymapp.core.model.PlateLoading
import at.leonhorner.justanothergymapp.core.model.PlateSet
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.plateBreakdown
import at.leonhorner.justanothergymapp.core.model.toKilograms
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.PlateSetForm
import java.util.Locale
import java.util.UUID
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Test

class PlateSetFormTests {
    @Test
    fun aNewPlateSetStartsWithTheUsualPlatesOfTheUnit() {
        val form =
            PlateSetForm(plateSet = null, suggestedName = "Free weights", unit = WeightUnit.lb)

        assertEquals("45", form.entries.first().weightText)
        assertEquals("Free weights", form.plateSet?.name)
        assertEquals(PlateSet.usualPlates(WeightUnit.lb), form.plateSet?.plates)
    }

    @Test
    fun changedPlatesAreStoredInKilogramsAndUnchangedOnesKeepTheirExactWeight() {
        val original = PlateSet(name = "Rack", plates = listOf(Plate(20.0, 4), Plate(5.0)))
        val form = PlateSetForm(original, suggestedName = "", unit = WeightUnit.lb)

        val changed =
            form
                .changeEntry(form.entries[0].copy(countText = ""))
                .changeEntry(form.entries[1].copy(weightText = "10"))

        assertEquals(original.id, changed.plateSet?.id)
        assertEquals(
            listOf(Plate(20.0), Plate(WeightUnit.lb.toKilograms(10.0))),
            changed.plateSet?.plates,
        )
    }

    @Test
    fun aPlateSetNeedsANameAndAtLeastOnePlate() {
        val form = PlateSetForm(plateSet = null, suggestedName = " ", unit = WeightUnit.kg)
        assertNull(form.plateSet)
        assertEquals("Rack", form.copy(name = " Rack ").plateSet?.name)

        val empty = form.copy(name = "Rack", entries = emptyList()).addEntry()
        assertEquals(empty, empty.addEntry())
        assertNull(empty.plateSet)
        assertEquals(
            listOf(Plate(20.0)),
            empty.changeEntry(empty.entries[0].copy(weightText = "20")).plateSet?.plates,
        )
    }

    @Test
    fun repeatedPlatesAreCountedAndTheNearestWeightNamesItsDifference() {
        val variant =
            Variant(
                exerciseId = UUID.randomUUID(),
                equipment = "Barbell",
                baseWeight = 20.0,
                plateLoading = PlateLoading.perSide,
            )
        val set = PlateSet(name = "Rack", plates = listOf(Plate(20.0), Plate(2.5)))

        val exact = variant.plateBreakdown(105.0, set)!!
        val nearest = variant.plateBreakdown(107.0, set)!!

        assertEquals(
            "2 × 20 + 2,5 kg pro Seite",
            AppFormatting.formatPlates(exact, WeightUnit.kg, isGerman = true, Locale.GERMANY),
        )
        assertEquals(
            "Nearest possible: 105 kg (−2 kg)",
            AppFormatting.formatNearestWeight(
                nearest,
                WeightKind.absolute,
                WeightUnit.kg,
                isGerman = false,
                Locale.US,
            ),
        )
    }
}
