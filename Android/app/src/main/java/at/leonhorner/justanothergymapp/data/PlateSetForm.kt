package at.leonhorner.justanothergymapp.data

import at.leonhorner.justanothergymapp.core.model.Plate
import at.leonhorner.justanothergymapp.core.model.PlateSet
import at.leonhorner.justanothergymapp.core.model.WeightMath
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.fromKilograms
import at.leonhorner.justanothergymapp.core.model.toKilograms
import java.util.UUID

/** Form state of a plate set. Numbers are in the unit of the gym. */
data class PlateSetForm(
    val name: String,
    val entries: List<Entry>,
    private val unit: WeightUnit,
    private val original: PlateSet?,
) {
    data class Entry(
        val id: UUID = UUID.randomUUID(),
        val weightText: String = "",
        /** Number of single plates, empty when there are always enough. */
        val countText: String = "",
    )

    /**
     * A new plate set starts with the usual plates, so that only missing ones have to be removed.
     */
    constructor(
        plateSet: PlateSet?,
        suggestedName: String,
        unit: WeightUnit,
    ) : this(
        name = plateSet?.name ?: suggestedName,
        entries =
            (plateSet?.usablePlates ?: PlateSet.usualPlates(unit)).map {
                Entry(
                    weightText = AppFormatting.formatWeightNumber(it.weight, unit),
                    countText = it.count?.toString().orEmpty(),
                )
            },
        unit = unit,
        original = plateSet,
    )

    /** The plate set to store, or `null` while the name or every plate is missing. */
    val plateSet: PlateSet?
        get() {
            val plates = entries.mapNotNull { entry ->
                AppFormatting.parseDecimalInput(entry.weightText)?.let {
                    Plate(toKilograms(it), entry.countText.toIntOrNull())
                }
            }
            return PlateSet(
                    id = original?.id ?: UUID.randomUUID(),
                    name = name.trim(),
                    plates = plates,
                )
                .normalized()
                .takeIf { it.name.isNotEmpty() && it.plates.isNotEmpty() }
        }

    /** The entry that waits for input after [addEntry]. */
    val emptyEntryId: UUID?
        get() = entries.firstOrNull { it.weightText.isBlank() }?.id

    /** Adds an empty entry at the end, or keeps the one that is still empty. */
    fun addEntry(): PlateSetForm =
        if (emptyEntryId != null) this else copy(entries = entries + Entry())

    fun changeEntry(entry: Entry): PlateSetForm =
        copy(entries = entries.map { if (it.id == entry.id) entry else it })

    fun removeEntry(id: UUID): PlateSetForm = copy(entries = entries.filterNot { it.id == id })

    /**
     * Plates whose number was not changed keep their exact weight, also when they are from the
     * other unit.
     */
    private fun toKilograms(value: Double): Double {
        val unchanged =
            original?.plates?.firstOrNull {
                WeightMath.areEqual(unit.fromKilograms(it.weight), value)
            }
        return unchanged?.weight ?: unit.toKilograms(value)
    }
}
