package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.export.AIExporter
import at.leonhorner.justanothergymapp.core.export.BackupCodec
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import java.time.Instant
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class VariantNameTests {
    private val exercise = Exercise(name = "Leg Press")

    private fun variant(name: String?) =
        Variant(exerciseId = exercise.id, equipment = "Plate Machine", name = name)

    private fun snapshot(vararg variants: Variant) =
        GymDataSnapshot(WeightUnit.kg, emptyList(), listOf(exercise), variants.toList())

    @Test
    fun aNameHasNoSpacesAroundItAndABlankOneCountsAsNone() {
        val names = listOf(" Sled 45° ", "  \n", "", null).map { variant(it).normalized().name }

        assertEquals(listOf("Sled 45°", null, null, null), names)
    }

    @Test
    fun aBackupKeepsTheNamesAndHasNoFieldForAVariantWithoutOne() {
        val named = snapshot(variant("Sled 45°"))
        val unnamed = snapshot(variant(null))

        val namedJson = BackupCodec.export(named, Instant.EPOCH)
        val unnamedJson = BackupCodec.export(unnamed, Instant.EPOCH)

        assertEquals(named.variants, BackupCodec.decode(namedJson).snapshot.variants)
        assertEquals(unnamed.variants, BackupCodec.decode(unnamedJson).snapshot.variants)
        assertFalse(unnamedJson.substringAfter("\"variants\"").contains("\"name\""))
    }

    @Test
    fun theExportForAiAssistantsNamesTheDevice() {
        val text = AIExporter.buildExportText(snapshot(variant("Sled 45°")), now = Instant.EPOCH)

        assertTrue(text.contains("- Leg Press — Plate Machine “Sled 45°” ("))
    }
}
