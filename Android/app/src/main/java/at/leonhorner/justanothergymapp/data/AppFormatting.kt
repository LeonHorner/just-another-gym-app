package at.leonhorner.justanothergymapp.data

import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.core.progression.ProgressionRationale
import java.text.NumberFormat
import java.util.Locale
import kotlin.math.max

/** Locale-aware formatting helpers matching iOS `AppFormatting.swift`. */
object AppFormatting {
    fun formatWeight(
        value: Double?,
        kind: WeightKind = WeightKind.absolute,
        unit: WeightUnit,
        locale: Locale = Locale.getDefault(),
        bwLabel: String = "BW",
    ): String {
        if (kind == WeightKind.bodyweight) return bwLabel
        if (value == null) return "—"
        val formatted = formatNumber(value, locale)
        return when (kind) {
            WeightKind.absolute -> "$formatted ${unit.rawValue}"
            WeightKind.added -> "+$formatted ${unit.rawValue}"
            WeightKind.assisted -> "−$formatted ${unit.rawValue}"
            WeightKind.bodyweight -> bwLabel
        }
    }

    fun formatSignedWeightCell(
        value: Double?,
        kind: WeightKind,
        locale: Locale = Locale.getDefault(),
        bwLabel: String = "BW",
    ): String {
        if (kind == WeightKind.bodyweight) return bwLabel
        if (value == null) return "—"
        val formatted = formatNumber(value, locale)
        return when (kind) {
            WeightKind.assisted -> "−$formatted"
            WeightKind.added -> "+$formatted"
            WeightKind.absolute -> formatted
            WeightKind.bodyweight -> bwLabel
        }
    }

    fun formatMachineLoadCue(
        breakdown: Variant.MachineLoadBreakdown,
        unit: WeightUnit,
        isGerman: Boolean,
        locale: Locale = Locale.getDefault(),
    ): String {
        val value = formatNumber(breakdown.value, locale)
        return when (breakdown.kind) {
            Variant.MachineLoadBreakdown.Kind.assistedMachineSetting ->
                if (isGerman) "Am Gerät: −$value ${unit.rawValue}" else "On machine: −$value ${unit.rawValue}"
            Variant.MachineLoadBreakdown.Kind.additionalPlates ->
                if (isGerman) "Scheiben laden: $value ${unit.rawValue}" else "Load plates: $value ${unit.rawValue}"
            Variant.MachineLoadBreakdown.Kind.totalAddedWithBase ->
                if (isGerman) "Mit Basis: +$value ${unit.rawValue}" else "With base: +$value ${unit.rawValue}"
        }
    }

    fun formatMachineLoadShort(
        breakdown: Variant.MachineLoadBreakdown,
        locale: Locale = Locale.getDefault(),
    ): String {
        val value = formatNumber(breakdown.value, locale)
        return when (breakdown.kind) {
            Variant.MachineLoadBreakdown.Kind.assistedMachineSetting -> "−$value"
            Variant.MachineLoadBreakdown.Kind.additionalPlates -> value
            Variant.MachineLoadBreakdown.Kind.totalAddedWithBase -> "+$value"
        }
    }

    fun formatNumber(value: Double, locale: Locale = Locale.getDefault()): String {
        val formatter = NumberFormat.getNumberInstance(locale).apply {
            isGroupingUsed = false
            minimumFractionDigits = 0
            maximumFractionDigits = 2
        }
        return formatter.format(value)
    }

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
        locale: Locale = Locale.getDefault(),
    ): String {
        val repsPart = set.reps?.toString() ?: "—"
        if (kind == WeightKind.bodyweight) return "BW × $repsPart"
        val weight = set.weight ?: return "— × $repsPart"
        val w = formatNumber(weight, locale)
        return when (kind) {
            WeightKind.added -> "+$w × $repsPart"
            WeightKind.assisted -> "−$w × $repsPart"
            else -> "$w × $repsPart"
        }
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

    fun weightKindLabel(kind: WeightKind, isGerman: Boolean): String = when (kind) {
        WeightKind.absolute -> if (isGerman) "Gesamtgewicht" else "Total weight"
        WeightKind.added -> if (isGerman) "Zusatzgewicht" else "Added weight"
        WeightKind.assisted -> if (isGerman) "Unterstützung" else "Assisted weight"
        WeightKind.bodyweight -> if (isGerman) "Körpergewicht" else "Bodyweight"
    }

    fun rationaleText(rationale: ProgressionRationale, isGerman: Boolean): String = when (rationale) {
        is ProgressionRationale.NoHistory ->
            if (isGerman) "Noch keine vorherige Einheit — Startgewicht eintragen." else "No previous session yet — log your starting weight."
        is ProgressionRationale.AllWorkingSetsReachedMax ->
            if (isGerman) "Alle Arbeitssätze am oberen Ende — jetzt steigern." else "All working sets hit the top of the range — move up next."
        is ProgressionRationale.HoldAndAddRep ->
            if (isGerman) "Gewicht halten und +1 Wdh. pro Satz anpeilen." else "Hold weight and aim for +1 rep per set."
        is ProgressionRationale.FirstSetBelowMin ->
            if (isGerman) "Erster Arbeitssatz unter Ziel — eine Stufe leichter." else "First working set was below target — step down one increment."
        is ProgressionRationale.StagnationDetected ->
            if (isGerman) {
                "Seit ${rationale.sessionsWithoutProgress} Einheiten kein Fortschritt — manueller Reset möglich."
            } else {
                "No progress for ${rationale.sessionsWithoutProgress} sessions — consider a manual reset."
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
            "Cable" -> "Kabelzug"
            "Machine" -> "Maschine"
            "Pull-Up Bar" -> "Klimmzugstange"
            "Dip Station" -> "Dip-Station"
            else -> raw
        }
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
