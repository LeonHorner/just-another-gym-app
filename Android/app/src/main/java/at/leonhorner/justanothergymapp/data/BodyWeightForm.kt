package at.leonhorner.justanothergymapp.data

import at.leonhorner.justanothergymapp.core.model.BodyWeightEntry
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.fromKilograms
import at.leonhorner.justanothergymapp.core.model.toKilograms
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.UUID
import kotlin.math.max
import kotlin.math.round

/** Input for logging or changing a body weight. The text is a number in [unit]. */
data class BodyWeightForm(
    val weightText: String,
    val measuredAt: Instant,
    val unit: WeightUnit,
    private val id: UUID,
    /** Keeps the exact value when the shown number is not changed. */
    private val startWeight: Double?,
) {
    /** The entry to save, or `null` while the weight is missing or implausible. */
    fun entry(): BodyWeightEntry? {
        val value = AppFormatting.parseDecimalInput(weightText) ?: return null
        val kilograms = unit.toKilograms(value, replacing = startWeight)
        if (!BodyWeightEntry.isValid(kilograms)) return null
        return BodyWeightEntry(id = id, measuredAt = measuredAt, weight = kilograms)
    }

    /**
     * Changes the weight by [steps] of 0.1 kg or 0.2 lb. Without a weight the first step shows a
     * usual one to go on from.
     */
    fun moved(steps: Int): BodyWeightForm {
        val current =
            AppFormatting.parseDecimalInput(weightText)
                ?: return copy(
                    weightText =
                        AppFormatting.formatNumber(if (unit == WeightUnit.kg) 70.0 else 150.0)
                )
        val next = max(0.0, current + steps * if (unit == WeightUnit.kg) 0.1 else 0.2)
        return copy(weightText = AppFormatting.formatNumber(round(next * 10) / 10))
    }

    /** Moves the measurement to [day], keeping its time of day but never into the future. */
    fun on(day: LocalDate, now: Instant, zone: ZoneId = ZoneId.systemDefault()): BodyWeightForm {
        val moved = day.atTime(measuredAt.atZone(zone).toLocalTime()).atZone(zone).toInstant()
        return copy(measuredAt = minOf(moved, now))
    }

    companion object {
        /** Starts with [entry], or for a new one with the weight of [latest]. */
        fun start(
            entry: BodyWeightEntry?,
            latest: BodyWeightEntry?,
            unit: WeightUnit,
            now: Instant,
        ): BodyWeightForm {
            val weight = (entry ?: latest)?.weight
            return BodyWeightForm(
                weightText =
                    weight?.let { AppFormatting.formatNumber(unit.fromKilograms(it)) }.orEmpty(),
                measuredAt = entry?.measuredAt ?: now,
                unit = unit,
                // Only the app that wrote a record of Health Connect can change it, so a changed
                // one is a new entry.
                id = entry?.takeIf { it.source == null }?.id ?: UUID.randomUUID(),
                startWeight = weight,
            )
        }
    }
}
