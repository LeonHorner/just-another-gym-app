package at.leonhorner.justanothergymapp.data

import java.util.UUID

/**
 * Equipment types offered for a variant: common presets plus every custom type already used by a
 * variant.
 */
object EquipmentCatalog {
    const val BODYWEIGHT = "Bodyweight"

    /**
     * Stored values. They stay English in every app language and are localized for display only.
     */
    val presets =
        listOf(
            "Barbell",
            "Dumbbell",
            "Kettlebell",
            "Smith Machine",
            "Machine",
            "Plate Machine",
            "Cable",
            "Pull-Up Bar",
            "Dip Station",
            "Dip Belt",
            "Resistance Band",
            BODYWEIGHT,
        )

    /** Equipment without anything to adjust, such as a seat, a pad or a pulley. */
    private val withoutSettings =
        setOf(
            "Barbell",
            "Dumbbell",
            "Kettlebell",
            "Pull-Up Bar",
            "Dip Station",
            "Dip Belt",
            "Resistance Band",
            BODYWEIGHT,
        )

    /**
     * Whether to offer machine settings while there are none yet. Custom types count as machines.
     */
    fun offersSettings(raw: String): Boolean = baseType(raw) !in withoutSettings

    /** Custom types from [used] that no preset covers, without duplicates, sorted by name. */
    fun customTypes(used: List<String>): List<String> =
        used
            .map { resolve(it) }
            .filter { it.isNotEmpty() && it !in presets }
            .distinctBy { it.lowercase() }
            .sortedBy { it.lowercase() }

    /** Types to filter by: only those behind [used], presets first. */
    fun filterOptions(used: List<String>): List<String> {
        val types = used.map(::baseType)
        return presets.filter { it in types } + customTypes(types)
    }

    /**
     * Maps typed or imported text to the preset or the [existing] custom type with the same name,
     * otherwise trims it.
     */
    fun resolve(raw: String, existing: List<String> = emptyList()): String {
        val trimmed = raw.trim()
        return presets.firstOrNull { preset ->
            preset.equals(trimmed, ignoreCase = true) ||
                AppFormatting.localizedEquipment(preset, isGerman = true)
                    .equals(trimmed, ignoreCase = true)
        } ?: existing.firstOrNull { it.equals(trimmed, ignoreCase = true) } ?: trimmed
    }

    /**
     * The preset behind a custom type with additions in parentheses: "Machine (Hall 2)" is a
     * "Machine".
     */
    fun baseType(raw: String): String {
        val resolved = resolve(raw)
        if (resolved in presets || !resolved.endsWith(")")) return resolved
        val base = resolved.substringBeforeLast("(").trim()
        return if (base.isEmpty() || base == resolved) resolved else baseType(base)
    }
}

/**
 * Form state for how the weight of a variant can change: by a step or between fixed weights, never
 * both.
 */
data class WeightIncrementForm(
    val mode: Mode,
    val stepText: String,
    val entries: List<Entry>,
) {
    enum class Mode {
        Step,
        FixedWeights,
    }

    data class Entry(val id: UUID = UUID.randomUUID(), val text: String = "")

    /** Takes and returns numbers in the unit of the editor. */
    constructor(
        weightStep: Double? = 2.5,
        availableWeights: List<Double>? = null,
    ) : this(
        mode = if (availableWeights.isNullOrEmpty()) Mode.Step else Mode.FixedWeights,
        stepText = weightStep?.let { AppFormatting.formatNumber(it) } ?: "",
        entries = availableWeights.orEmpty().map { Entry(text = AppFormatting.formatNumber(it)) },
    )

    /** The step to store, or `null` while fixed weights are used. */
    val weightStep: Double?
        get() = AppFormatting.parseDecimalInput(stepText)?.takeIf { mode == Mode.Step && it > 0.0 }

    /** The weights to store, or `null` while a step is used. */
    val availableWeights: List<Double>?
        get() =
            entries
                .mapNotNull { AppFormatting.parseDecimalInput(it.text) }
                .filter { it >= 0.0 }
                .takeIf { mode == Mode.FixedWeights && it.isNotEmpty() }

    /** Fixed weights need at least one entry. Without a step the weight is entered freely. */
    val isValid: Boolean
        get() = mode == Mode.Step || availableWeights != null

    /** Adds an empty entry at the end, or keeps the one that is still empty. */
    fun addEntry(): WeightIncrementForm =
        if (emptyEntryId != null) this else copy(entries = entries + Entry())

    /** The entry that waits for input after [addEntry]. */
    val emptyEntryId: UUID?
        get() = entries.firstOrNull { it.text.isBlank() }?.id

    fun changeEntry(id: UUID, text: String): WeightIncrementForm =
        copy(entries = entries.map { if (it.id == id) it.copy(text = text) else it })

    fun removeEntry(id: UUID): WeightIncrementForm = copy(entries = entries.filter { it.id != id })
}
