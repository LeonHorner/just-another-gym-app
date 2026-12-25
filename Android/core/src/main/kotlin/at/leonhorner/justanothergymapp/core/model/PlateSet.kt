@file:UseSerializers(UuidSerializer::class)

package at.leonhorner.justanothergymapp.core.model

import java.util.UUID
import kotlinx.serialization.Serializable
import kotlinx.serialization.UseSerializers

/** Where the plates of a variant go. */
@Serializable
enum class PlateLoading {
    /** The same plates on both sides (e.g., barbell, leg press). */
    perSide,

    /** All plates in one place (e.g., dip belt, T-bar row). */
    total,
}

/** Plates of one weight that can be loaded. */
@Serializable
data class Plate(
    /** Weight of a single plate in kilograms. */
    val weight: Double,
    /** Number of single plates, or `null` when there are always enough. */
    val count: Int? = null,
)

/** Named plates of one area in a gym, for example "Free weights" or "Leg press". */
@Serializable
data class PlateSet(
    val id: UUID = UUID.randomUUID(),
    val name: String,
    val plates: List<Plate> = emptyList(),
) {
    /** Usable plates, heaviest first, each weight once. */
    val usablePlates: List<Plate>
        get() =
            plates
                .filter { it.weight.isFinite() && it.weight > 0.0 && (it.count ?: 1) > 0 }
                .sortedByDescending { it.weight }
                .fold(emptyList()) { result, plate ->
                    val isRepeated =
                        result.lastOrNull()?.let { WeightMath.areEqual(it.weight, plate.weight) } ==
                            true
                    if (isRepeated) result else result + plate
                }

    fun normalized(): PlateSet = copy(plates = usablePlates)

    companion object {
        /** The usual plates of a gym, to start a new set with. */
        fun usualPlates(unit: WeightUnit): List<Plate> {
            val weights =
                if (unit == WeightUnit.kg) {
                    listOf(25.0, 20.0, 15.0, 10.0, 5.0, 2.5, 1.25)
                } else {
                    listOf(45.0, 35.0, 25.0, 10.0, 5.0, 2.5)
                }
            return weights.map { Plate(unit.toKilograms(it)) }
        }
    }
}

/** The plate set that a variant uses in a gym instead of the default one. */
@Serializable data class PlateSetAssignment(val variantId: UUID, val plateSetId: UUID)

/** The marked plate set, otherwise the first one. */
val Gym.defaultPlateSet: PlateSet?
    get() = plateSets.firstOrNull { it.id == defaultPlateSetId } ?: plateSets.firstOrNull()

/** The plate set chosen for the variant in this gym, or `null` when it uses the default one. */
fun Gym.assignedPlateSet(variantId: UUID): PlateSet? {
    val assignment = plateSetAssignments.firstOrNull { it.variantId == variantId } ?: return null
    return plateSets.firstOrNull { it.id == assignment.plateSetId }
}

/** The plate set to use for the variant in this gym. */
fun Gym.plateSetFor(variantId: UUID): PlateSet? = assignedPlateSet(variantId) ?: defaultPlateSet

/** Adds the plate set or replaces the one with the same id. */
fun Gym.savingPlateSet(plateSet: PlateSet): Gym {
    val normalized = plateSet.normalized()
    val sets =
        if (plateSets.any { it.id == plateSet.id }) {
            plateSets.map { if (it.id == plateSet.id) normalized else it }
        } else {
            plateSets + normalized
        }
    return copy(plateSets = sets).markingDefault()
}

/** Variants that used the removed plate set follow the default one again. */
fun Gym.removingPlateSet(id: UUID): Gym =
    copy(
            plateSets = plateSets.filterNot { it.id == id },
            plateSetAssignments = plateSetAssignments.filterNot { it.plateSetId == id },
        )
        .markingDefault()

private fun Gym.markingDefault(): Gym = copy(defaultPlateSetId = defaultPlateSet?.id)

/** Uses the plate set for the variant in this gym, or the default one with `null`. */
fun Gym.assigningPlateSet(plateSetId: UUID?, variantId: UUID): Gym {
    val others = plateSetAssignments.filterNot { it.variantId == variantId }
    val added =
        plateSets.firstOrNull { it.id == plateSetId }?.let { PlateSetAssignment(variantId, it.id) }
    return copy(plateSetAssignments = others + listOfNotNull(added))
}
