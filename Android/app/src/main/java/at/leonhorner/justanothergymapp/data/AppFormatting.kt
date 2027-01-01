package at.leonhorner.justanothergymapp.data

import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.KILOGRAMS_PER_POUND
import at.leonhorner.justanothergymapp.core.model.PlateBreakdown
import at.leonhorner.justanothergymapp.core.model.PlateLoading
import at.leonhorner.justanothergymapp.core.model.PlateSet
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.core.model.fromKilograms
import at.leonhorner.justanothergymapp.core.progression.ProgressionRationale
import at.leonhorner.justanothergymapp.core.statistics.SetComparison
import at.leonhorner.justanothergymapp.core.statistics.WorkoutImprovement
import java.text.NumberFormat
import java.util.Locale
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.round
import kotlin.math.sign

/** Locale-aware formatting helpers matching iOS `AppFormatting.swift`. */
object AppFormatting {
    /** Number to show in [unit] for a weight stored in kilograms. */
    fun formatWeightNumber(
        kilograms: Double,
        unit: WeightUnit,
        locale: Locale = Locale.getDefault(),
    ): String = formatNumber(unit.fromKilograms(kilograms), locale)

    /** Training volume as a whole number, because decimals say nothing in sums of thousands. */
    fun formatVolume(
        kilograms: Double,
        unit: WeightUnit,
        locale: Locale = Locale.getDefault(),
    ): String = "${formatNumber(round(unit.fromKilograms(kilograms)), locale)} ${unit.rawValue}"

    /** Short form that stands in place of a weight for bodyweight exercises. */
    fun bodyweightLabel(locale: Locale = Locale.getDefault()): String =
        if (isGermanLocale(locale)) "KGw" else "BW"

    /** [value] is in kilograms, like every weight passed to these helpers, and shown in [unit]. */
    fun formatWeight(
        value: Double?,
        kind: WeightKind = WeightKind.absolute,
        unit: WeightUnit,
        locale: Locale = Locale.getDefault(),
    ): String {
        if (kind == WeightKind.bodyweight) return bodyweightLabel(locale)
        if (value == null) return "—"
        val formatted = formatWeightNumber(value, unit, locale)
        return when (kind) {
            WeightKind.absolute -> "$formatted ${unit.rawValue}"
            WeightKind.added -> "+$formatted ${unit.rawValue}"
            WeightKind.assisted -> "−$formatted ${unit.rawValue}"
            WeightKind.bodyweight -> bodyweightLabel(locale)
        }
    }

    fun formatSignedWeightCell(
        value: Double?,
        kind: WeightKind,
        unit: WeightUnit,
        locale: Locale = Locale.getDefault(),
    ): String {
        if (kind == WeightKind.bodyweight) return bodyweightLabel(locale)
        if (value == null) return "—"
        val formatted = formatWeightNumber(value, unit, locale)
        return when (kind) {
            WeightKind.assisted -> "−$formatted"
            WeightKind.added -> "+$formatted"
            WeightKind.absolute -> formatted
            WeightKind.bodyweight -> bodyweightLabel(locale)
        }
    }

    fun formatMachineLoadCue(
        breakdown: Variant.MachineLoadBreakdown,
        unit: WeightUnit,
        isGerman: Boolean,
        locale: Locale = Locale.getDefault(),
    ): String {
        val value = formatWeightNumber(breakdown.value, unit, locale)
        return when (breakdown.kind) {
            Variant.MachineLoadBreakdown.Kind.assistedMachineSetting ->
                if (isGerman) "Am Gerät: −$value ${unit.rawValue}"
                else "On machine: −$value ${unit.rawValue}"
            Variant.MachineLoadBreakdown.Kind.additionalPlates ->
                if (isGerman) "Scheiben laden: $value ${unit.rawValue}"
                else "Load plates: $value ${unit.rawValue}"
            Variant.MachineLoadBreakdown.Kind.totalAddedWithBase ->
                if (isGerman) "Mit Basis: +$value ${unit.rawValue}"
                else "With base: +$value ${unit.rawValue}"
        }
    }

    /** The plates to load, for example "20 + 2 × 2.5 kg per side". */
    fun formatPlates(
        breakdown: PlateBreakdown,
        unit: WeightUnit,
        isGerman: Boolean,
        locale: Locale = Locale.getDefault(),
    ): String {
        if (breakdown.plates.isEmpty()) return if (isGerman) "Keine Scheiben" else "No plates"
        val plates =
            breakdown.plates.joinToString(" + ") { stack ->
                val weight = formatWeightNumber(stack.weight, unit, locale)
                if (stack.count > 1) "${stack.count} × $weight" else weight
            }
        val side =
            when {
                breakdown.loading == PlateLoading.total -> ""
                isGerman -> " pro Seite"
                else -> " per side"
            }
        return "$plates ${unit.rawValue}$side"
    }

    /** Names the weight the plates can reach and how far it is from the target. */
    fun formatNearestWeight(
        breakdown: PlateBreakdown,
        kind: WeightKind,
        unit: WeightUnit,
        isGerman: Boolean,
        locale: Locale = Locale.getDefault(),
    ): String {
        val nearest = formatWeight(breakdown.achievableWeight, kind, unit, locale)
        val sign = if (breakdown.difference < 0) "−" else "+"
        val difference = formatWeight(abs(breakdown.difference), unit = unit, locale = locale)
        val label = if (isGerman) "Nächstmöglich" else "Nearest possible"
        return "$label: $nearest ($sign$difference)"
    }

    fun formatPlateSummary(
        plateSet: PlateSet,
        unit: WeightUnit,
        locale: Locale = Locale.getDefault(),
    ): String =
        "${plateSet.usablePlates.joinToString(" · ") { formatWeightNumber(it.weight, unit, locale) }} ${unit.rawValue}"

    /** A sum with the body weight, rounded to the decimal that a scale shows. */
    fun formatTotalLoad(
        kilograms: Double,
        unit: WeightUnit,
        locale: Locale = Locale.getDefault(),
    ): String {
        val value = if (unit == WeightUnit.kg) kilograms else kilograms / KILOGRAMS_PER_POUND
        return "${formatNumber(round(value * 10) / 10, locale)} ${unit.rawValue}"
    }

    /** Difference between two body weights with its sign and one decimal, for example "−1.4 kg". */
    fun formatWeightChange(
        kilograms: Double,
        unit: WeightUnit,
        locale: Locale = Locale.getDefault(),
    ): String {
        val value = if (unit == WeightUnit.kg) kilograms else kilograms / KILOGRAMS_PER_POUND
        // A half is rounded away from zero, like on iOS.
        val rounded = sign(value) * roundToTenth(abs(value))
        return "${formatSigned(rounded, locale)} ${unit.rawValue}"
    }

    fun formatSigned(value: Double, locale: Locale = Locale.getDefault()): String {
        val sign =
            when {
                value > 0 -> "+"
                value < 0 -> "−"
                else -> "±"
            }
        return "$sign${formatNumber(abs(value), locale)}"
    }

    fun formatNumber(value: Double, locale: Locale = Locale.getDefault()): String {
        val formatter =
            NumberFormat.getNumberInstance(locale).apply {
                isGroupingUsed = false
                minimumFractionDigits = 0
                maximumFractionDigits = 2
            }
        return formatter.format(value)
    }

    /**
     * Estimated 10RM in [unit], rounded to one decimal, because it is no weight that can be loaded.
     */
    fun formatTenRM(
        kilograms: Double,
        unit: WeightUnit,
        locale: Locale = Locale.getDefault(),
    ): String = formatNumber(roundToTenth(inUnit(kilograms, unit)), locale)

    /**
     * Change to the previous session with its sign, for example "+1.1". Shows repetitions if the
     * set has no 10RM.
     */
    fun formatDifference(
        comparison: SetComparison,
        unit: WeightUnit,
        locale: Locale = Locale.getDefault(),
    ): String {
        val kilograms = comparison.tenRMDifference
        if (kilograms == null) {
            val reps = comparison.repsDifference
            return "${if (reps < 0) "−" else "+"}${abs(reps)}"
        }
        val value = abs(inUnit(kilograms, unit))
        // With very light weights a repetition is less than a tenth, which must not read as no
        // difference.
        val shown = roundToTenth(value).takeIf { it > 0 } ?: value
        return "${if (kilograms < 0) "−" else "+"}${formatNumber(shown, locale)}"
    }

    private fun inUnit(kilograms: Double, unit: WeightUnit): Double =
        if (unit == WeightUnit.kg) kilograms else kilograms / KILOGRAMS_PER_POUND

    private fun roundToTenth(value: Double): Double = floor(value * 10 + 0.5) / 10

    /** Weekly sets with one decimal, because secondary muscles count half. */
    fun roundSetCount(sets: Double): Double = floor(sets * 10 + 0.5) / 10

    fun formatDuration(seconds: Int?): String {
        if (seconds == null || seconds <= 0) return "—"
        val hours = seconds / 3600
        val minutes = (seconds % 3600) / 60
        return if (hours > 0) "${hours}h ${minutes}m" else "${max(1, minutes)} min"
    }

    fun formatCountdown(seconds: Int): String {
        val clamped = max(0, seconds)
        val mins = clamped / 60
        val secs = clamped % 60
        return String.format(Locale.US, "%d:%02d", mins, secs)
    }

    fun formatSetCompact(
        set: WorkoutSet,
        kind: WeightKind = WeightKind.absolute,
        unit: WeightUnit,
        locale: Locale = Locale.getDefault(),
    ): String {
        val repsPart = set.reps?.toString() ?: "—"
        if (kind == WeightKind.bodyweight) return "${bodyweightLabel(locale)} × $repsPart"
        val weight = set.weight ?: return "— × $repsPart"
        val w = formatWeightNumber(weight, unit, locale)
        return when (kind) {
            WeightKind.added -> "+$w × $repsPart"
            WeightKind.assisted -> "−$w × $repsPart"
            else -> "$w × $repsPart"
        }
    }

    /**
     * All sets of an exercise in short form: the weight is only repeated when it changes, for
     * example "60 kg × 10 · 9, 55 kg × 12".
     */
    fun formatSets(
        sets: List<WorkoutSet>,
        kind: WeightKind,
        unit: WeightUnit,
        locale: Locale = Locale.getDefault(),
    ): String {
        /** Repetitions of further sets with the same weight are added while [isOpen]. */
        class Group(val isOpen: Boolean, val weight: Double?, var text: String)
        val groups = mutableListOf<Group>()
        for (set in sets) {
            val isOpen =
                set.reps != null && set.distanceMeters == null && set.durationSeconds == null
            val weight = set.weight.takeIf { kind != WeightKind.bodyweight }
            val last = groups.lastOrNull()
            if (isOpen && last != null && last.isOpen && last.weight == weight) {
                last.text += " · ${set.reps}"
            } else {
                groups += Group(isOpen, weight, formatLoggedSet(set, kind, unit, locale))
            }
        }
        return groups.joinToString(", ") { it.text }
    }

    /**
     * Full description of a logged set, including cardio-style sets without weight and repetitions.
     */
    fun formatLoggedSet(
        set: WorkoutSet,
        kind: WeightKind,
        unit: WeightUnit,
        locale: Locale = Locale.getDefault(),
    ): String {
        val distanceAndTime =
            listOfNotNull(
                set.distanceMeters?.let { "${formatNumber(it, locale)} m" },
                set.durationSeconds?.let { formatCountdown(it) },
            )
        val hasLoad = distanceAndTime.isEmpty() || set.weight != null || set.reps != null
        val load =
            "${formatWeight(set.weight, kind, unit, locale)} × ${set.reps ?: "—"}"
                .takeIf { hasLoad }
        return (listOfNotNull(load) + distanceAndTime).joinToString(" · ")
    }

    fun improvementText(
        improvement: WorkoutImprovement,
        kind: WeightKind,
        unit: WeightUnit,
        isGerman: Boolean,
        locale: Locale = Locale.getDefault(),
    ): String =
        when (improvement) {
            is WorkoutImprovement.MoreWeight -> {
                val difference =
                    formatWeight(
                        abs(improvement.to - improvement.from),
                        unit = unit,
                        locale = locale,
                    )
                when {
                    kind == WeightKind.assisted && isGerman ->
                        "$difference weniger Unterstützung als beim letzten Mal"
                    kind == WeightKind.assisted -> "$difference less assistance than last time"
                    isGerman -> "$difference mehr als beim letzten Mal"
                    else -> "$difference more than last time"
                }
            }
            is WorkoutImprovement.MoreReps -> {
                val gained = improvement.gained
                when {
                    isGerman && gained == 1 -> "1 Wiederholung mehr als beim letzten Mal"
                    isGerman -> "$gained Wiederholungen mehr als beim letzten Mal"
                    gained == 1 -> "1 more rep than last time"
                    else -> "$gained more reps than last time"
                }
            }
            is WorkoutImprovement.RecordWeight ->
                (if (isGerman) "Neues Bestgewicht: " else "New best weight: ") +
                    formatWeight(improvement.weight, kind, unit, locale)
            is WorkoutImprovement.RecordReps ->
                if (isGerman) "Neue Bestleistung: ${improvement.reps} Wiederholungen"
                else "New best reps: ${improvement.reps}"
            is WorkoutImprovement.RecordEstimated1RM ->
                (if (isGerman) "Neues bestes geschätztes 1RM: " else "New best estimated 1RM: ") +
                    formatWeight(improvement.weight, unit = unit, locale = locale)
        }

    fun setProgressLabel(ordinal: Int, total: Int, isGerman: Boolean): String =
        if (isGerman) "Satz $ordinal/$total" else "Set $ordinal/$total"

    fun warmUpLabel(isGerman: Boolean): String = if (isGerman) "Aufwärmsatz" else "Warm-up"

    fun formatRepRange(range: RepRange): String =
        if (range.min == range.max) "${range.min}" else "${range.min}–${range.max}"

    fun parseDecimalInput(raw: String): Double? {
        val normalized = raw.trim().replace(',', '.')
        if (normalized.isEmpty()) return null
        return normalized.toDoubleOrNull()?.takeIf { it.isFinite() }
    }

    fun weightKindLabel(kind: WeightKind, isGerman: Boolean): String =
        when (kind) {
            WeightKind.absolute -> if (isGerman) "Gesamtgewicht" else "Total weight"
            WeightKind.added -> if (isGerman) "Zusatzgewicht" else "Added weight"
            WeightKind.assisted -> if (isGerman) "Unterstützung" else "Assisted weight"
            WeightKind.bodyweight -> if (isGerman) "Körpergewicht" else "Bodyweight"
        }

    fun rationaleText(rationale: ProgressionRationale, isGerman: Boolean): String =
        when (rationale) {
            is ProgressionRationale.NoHistory ->
                if (isGerman) "Noch kein vorheriges Training — Startgewicht eintragen."
                else "No previous session yet — log your starting weight."
            is ProgressionRationale.AllWorkingSetsReachedMax ->
                if (isGerman) "Alle Arbeitssätze am oberen Ende — jetzt steigern."
                else "All working sets hit the top of the range — move up now."
            is ProgressionRationale.LaterSetWasBetter ->
                if (isGerman) {
                    "Letztes Mal war ein schwererer Satz besser als der erste — starte gleich mit diesem Gewicht."
                } else {
                    "A heavier set beat your first one last time — start with that weight."
                }
            is ProgressionRationale.HoldAndAddRep ->
                if (isGerman) "Gewicht halten und +1 Wdh. pro Satz anpeilen."
                else "Hold weight and aim for +1 rep per set."
            is ProgressionRationale.FirstSetBelowMin ->
                if (isGerman) "Erster Arbeitssatz unter Ziel — eine Stufe leichter."
                else "First working set was below target — step down one increment."
            is ProgressionRationale.StagnationDetected ->
                if (isGerman) {
                    "Seit ${rationale.sessionsWithoutProgress} Trainings kein Fortschritt."
                } else {
                    "No progress for ${rationale.sessionsWithoutProgress} sessions."
                }
            is ProgressionRationale.AfterBreak ->
                if (isGerman) {
                    "Zuletzt vor ${rationale.weeks} Wochen: gleiche Wiederholungen, noch keine Steigerung."
                } else {
                    "Last done ${rationale.weeks} weeks ago: same reps as last time, no increase yet."
                }
            is ProgressionRationale.InSessionReduction ->
                if (isGerman) {
                    "Unter ${rationale.repMin} Wdh. — leichteres Gewicht für übrige Sätze empfohlen."
                } else {
                    "Below ${rationale.repMin} reps — lighter weight suggested for remaining sets."
                }
        }

    fun localizedEquipment(raw: String, isGerman: Boolean): String {
        if (!isGerman) return raw
        return when (raw) {
            "Barbell" -> "Langhantel"
            "Dumbbell" -> "Kurzhantel"
            "Smith Machine" -> "Multipresse"
            "Plate Machine" -> "Plate-loaded-Maschine"
            "Resistance Band" -> "Widerstandsband"
            "Bodyweight" -> "Körpergewicht"
            "Cable" -> "Kabelzug"
            "Machine" -> "Maschine"
            "Pull-Up Bar" -> "Klimmzugstange"
            "Dip Station" -> "Dip-Station"
            "Dip Belt" -> "Dip-Gürtel"
            else -> raw
        }
    }

    /** The user's name of the variant, or its equipment without one. */
    fun variantName(variant: Variant, isGerman: Boolean): String =
        variant.name ?: localizedEquipment(variant.equipment, isGerman)

    /** Like [variantName], but a name is followed by the equipment. */
    fun variantDescription(variant: Variant, isGerman: Boolean): String =
        listOfNotNull(variant.name, localizedEquipment(variant.equipment, isGerman))
            .joinToString(" · ")

    /** Primary muscles and types of equipment, for example "Chest · Cable, Machine". */
    fun exerciseDetails(exercise: Exercise, variants: List<Variant>, isGerman: Boolean): String {
        val types =
            EquipmentCatalog.filterOptions(
                variants.filter { it.exerciseId == exercise.id }.map { it.equipment }
            )
        return listOf(
                exercise.primaryMuscles.joinToString { localizedMuscle(it, isGerman) },
                types.joinToString { localizedEquipment(it, isGerman) },
            )
            .filter { it.isNotEmpty() }
            .joinToString(" · ")
    }

    /** The first selected value and the number of further ones, for example "Cable +1". */
    fun filterTitle(selected: List<String>, placeholder: String): String =
        when (selected.size) {
            0 -> placeholder
            1 -> selected.first()
            else -> "${selected.first()} +${selected.size - 1}"
        }

    fun localizedMuscle(raw: String, isGerman: Boolean): String {
        if (!isGerman) return raw
        return when (raw) {
            "Chest" -> "Brust"
            "Back" -> "Rücken"
            "Triceps" -> "Trizeps"
            "Biceps" -> "Bizeps"
            "Front Delts" -> "Vordere Schulter"
            "Side Delts" -> "Seitliche Schulter"
            "Rear Delts" -> "Hintere Schulter"
            "Traps" -> "Nacken"
            "Forearms" -> "Unterarme"
            "Quads" -> "Quadrizeps"
            "Hamstrings" -> "Beinbeuger"
            "Glutes" -> "Gesäß"
            "Adductors" -> "Adduktoren"
            "Lower Back" -> "Unterer Rücken"
            "Calves" -> "Waden"
            "Abs" -> "Bauch"
            else -> raw
        }
    }

    fun isGermanLocale(locale: Locale = Locale.getDefault()): Boolean =
        locale.language.lowercase(Locale.US).startsWith("de")
}
