package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.export.BackupCodec
import at.leonhorner.justanothergymapp.core.model.Gym
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.Plate
import at.leonhorner.justanothergymapp.core.model.PlateLoading
import at.leonhorner.justanothergymapp.core.model.PlateSet
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.assignedPlateSet
import at.leonhorner.justanothergymapp.core.model.assigningPlateSet
import at.leonhorner.justanothergymapp.core.model.defaultPlateSet
import at.leonhorner.justanothergymapp.core.model.fromKilograms
import at.leonhorner.justanothergymapp.core.model.plateBreakdown
import at.leonhorner.justanothergymapp.core.model.plateSetFor
import at.leonhorner.justanothergymapp.core.model.removingPlateSet
import at.leonhorner.justanothergymapp.core.model.savingPlateSet
import at.leonhorner.justanothergymapp.core.model.toKilograms
import java.time.Instant
import java.util.UUID
import kotlin.math.abs
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.DynamicTest
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.TestFactory

@Serializable
private data class PlateCasesDocument(val cases: List<CaseSpec>) {
    @Serializable
    data class CaseSpec(
        val id: String,
        val unit: WeightUnit,
        val variant: VariantSpec,
        val plates: List<Plate>,
        val weight: Double,
        val expected: ExpectedSpec,
    )

    @Serializable
    data class VariantSpec(
        val weightKind: WeightKind,
        val plateLoading: PlateLoading,
        val baseWeight: Double? = null,
    )

    @Serializable
    data class ExpectedSpec(
        val plates: List<Plate>,
        val achievableWeight: Double,
        val isExact: Boolean,
    )
}

class PlateTests {
    private val rack = PlateSet(name = "Rack", plates = listOf(Plate(20.0)))
    private val small = PlateSet(name = "Small", plates = listOf(Plate(5.0)))
    private val gym =
        Gym(name = "North", plateSets = listOf(rack, small), defaultPlateSetId = rack.id)

    @TestFactory
    fun loadsThePlatesOfTheSpec(): List<DynamicTest> {
        val json = Json { ignoreUnknownKeys = true }
        val document =
            json.decodeFromString<PlateCasesDocument>(
                RepoPaths.file("spec/plates/cases.json").readText()
            )
        return document.cases.map { case ->
            DynamicTest.dynamicTest(case.id) {
                val unit = case.unit
                val variant =
                    Variant(
                        exerciseId = UUID.randomUUID(),
                        equipment = "Barbell",
                        weightKind = case.variant.weightKind,
                        baseWeight = case.variant.baseWeight?.let { unit.toKilograms(it) },
                        plateLoading = case.variant.plateLoading,
                    )
                val set =
                    PlateSet(
                        name = "Rack",
                        plates = case.plates.map { it.copy(weight = unit.toKilograms(it.weight)) },
                    )

                val result = variant.plateBreakdown(unit.toKilograms(case.weight), set)!!

                assertEquals(
                    case.expected.plates,
                    result.plates.map { Plate(unit.fromKilograms(it.weight), it.count) },
                )
                assertEquals(
                    case.expected.achievableWeight,
                    unit.fromKilograms(result.achievableWeight),
                )
                assertEquals(case.expected.isExact, result.isExact)
            }
        }
    }

    @Test
    fun aWeightInKilogramsWithPlatesInPoundsNamesTheDifference() {
        val variant =
            Variant(
                exerciseId = UUID.randomUUID(),
                equipment = "Barbell",
                baseWeight = 20.0,
                plateLoading = PlateLoading.perSide,
            )
        val set =
            PlateSet(
                name = "Rack",
                plates = PlateSet.usualPlates(WeightUnit.lb) + Plate(1.0, count = 4),
            )

        val result = variant.plateBreakdown(62.7, set)!!

        // 45 lb and 1 kg on each side of a 20 kg bar.
        assertEquals(listOf(1, 1), result.plates.map { it.count })
        assertEquals(20 + 2 * 21.41165665, result.achievableWeight, 1e-6)
        assertFalse(result.isExact)
    }

    @Test
    fun calculatesNothingWithoutTheOptionAWeightOrLoadablePlates() {
        fun breakdown(kind: WeightKind, loading: PlateLoading?, weight: Double?) =
            Variant(
                    exerciseId = UUID.randomUUID(),
                    equipment = "Machine",
                    weightKind = kind,
                    plateLoading = loading,
                )
                .plateBreakdown(weight, rack)

        assertNull(breakdown(WeightKind.absolute, null, 60.0))
        assertNull(breakdown(WeightKind.assisted, PlateLoading.perSide, 60.0))
        assertNull(breakdown(WeightKind.bodyweight, PlateLoading.total, 60.0))
        assertNull(breakdown(WeightKind.absolute, PlateLoading.perSide, null))
        assertNull(breakdown(WeightKind.absolute, PlateLoading.perSide, Double.POSITIVE_INFINITY))
    }

    @Test
    fun aMistypedWeightAndOddPlatesAreStillCalculatedQuickly() {
        val variant =
            Variant(
                exerciseId = UUID.randomUUID(),
                equipment = "Barbell",
                plateLoading = PlateLoading.total,
            )
        val set = PlateSet(name = "Rack", plates = listOf(Plate(20.001), Plate(0.013)))

        assertTrue(abs(variant.plateBreakdown(1_000_000.0, set)!!.difference) < 20)
    }

    @Test
    fun keepsUsablePlatesHeaviestFirstAndEachWeightOnce() {
        val plates =
            listOf(Plate(5.0), Plate(20.0, 4), Plate(0.0), Plate(10.0, 0), Plate(20.0), Plate(-5.0))

        assertEquals(
            listOf(Plate(20.0, 4), Plate(5.0)),
            PlateSet(name = "Rack", plates = plates).normalized().plates,
        )
    }

    @Test
    fun theFirstPlateSetBecomesTheDefaultUntilAnotherOneIsMarked() {
        val empty = Gym(name = "North")
        assertNull(empty.plateSetFor(UUID.randomUUID()))

        val filled = empty.savingPlateSet(rack).savingPlateSet(small)
        assertEquals(rack, filled.defaultPlateSet)
        assertEquals(
            small,
            filled.copy(defaultPlateSetId = small.id).plateSetFor(UUID.randomUUID()),
        )
    }

    @Test
    fun aVariantUsesItsAssignedPlateSetAndTheDefaultOneWithoutAnAssignment() {
        val variantId = UUID.randomUUID()

        val assigned = gym.assigningPlateSet(small.id, variantId)
        assertEquals(small, assigned.plateSetFor(variantId))
        assertEquals(rack, assigned.plateSetFor(UUID.randomUUID()))

        val reset = assigned.assigningPlateSet(null, variantId)
        assertNull(reset.assignedPlateSet(variantId))
        assertEquals(rack, reset.plateSetFor(variantId))
    }

    @Test
    fun removingAPlateSetAlsoRemovesItsAssignmentsAndItsDefaultMark() {
        val variantId = UUID.randomUUID()

        val changed = gym.assigningPlateSet(rack.id, variantId).removingPlateSet(rack.id)

        assertTrue(changed.plateSetAssignments.isEmpty())
        assertEquals(small.id, changed.defaultPlateSetId)
        assertEquals(small, changed.plateSetFor(variantId))
    }

    @Test
    fun savingAnExistingPlateSetChangesItInPlace() {
        val renamed = rack.copy(name = "Free weights")

        assertEquals(listOf(renamed, small), gym.savingPlateSet(renamed).plateSets)
    }

    @Test
    fun aBackupKeepsPlateSetsAssignmentsAndTheLoadingOfVariants() {
        val variant =
            Variant(
                exerciseId = UUID.randomUUID(),
                equipment = "Barbell",
                plateLoading = PlateLoading.perSide,
            )
        val snapshot =
            GymDataSnapshot(
                gyms = listOf(gym.assigningPlateSet(small.id, variant.id)),
                variants = listOf(variant),
            )

        assertEquals(
            snapshot,
            BackupCodec.decode(BackupCodec.export(snapshot, Instant.EPOCH)).snapshot,
        )
    }

    @Test
    fun aFileWithPlatesInPoundsIsConvertedToKilograms() {
        val json =
            """
            {"formatVersion": 1, "exportedAt": "2026-12-23T12:00:00Z", "weightUnit": "lb", "gyms": [
              {"id": "11111111-1111-1111-1111-111111111111", "name": "North", "plateSets": [
                {"id": "22222222-2222-2222-2222-222222222222", "name": "Rack", "plates": [{"weight": 45, "count": 4}]}
              ]}]}
        """

        val plates = BackupCodec.decode(json).gyms.single().defaultPlateSet!!.plates

        assertEquals(listOf(Plate(WeightUnit.lb.toKilograms(45.0), 4)), plates)
    }
}
