package at.leonhorner.justanothergymapp.core.model

import java.util.UUID
import kotlin.math.abs
import kotlin.math.round

/*
 * Conversion between stored weights and the unit of a gym.
 *
 * Every weight is stored in kilograms, so switching a unit or a gym never touches saved data.
 * A weight entered in pounds is stored as its exact equivalent in kilograms.
 */

/** Exact by definition of the international pound. */
const val KILOGRAMS_PER_POUND: Double = 0.45359237

/**
 * The unit in which a stored weight was entered. Weights entered in kilograms have at most three
 * decimals, which the equivalent of a practical weight in pounds never has.
 */
fun WeightUnit.Companion.entryUnit(kilograms: Double): WeightUnit {
    val grams = kilograms * 1000
    return if (abs(grams - round(grams)) < 1e-6) WeightUnit.kg else WeightUnit.lb
}

/** The number to show for a stored weight, for example 176.4 for 80 kg and 175 for 175 lb. */
fun WeightUnit.fromKilograms(kilograms: Double): Double {
    val isKilogramEntry = WeightUnit.entryUnit(kilograms) == WeightUnit.kg
    return when (this) {
        WeightUnit.kg -> if (isKilogramEntry) kilograms else round(kilograms * 100) / 100
        WeightUnit.lb -> {
            val scale = if (isKilogramEntry) 10.0 else 100.0
            round(kilograms / KILOGRAMS_PER_POUND * scale) / scale
        }
    }
}

/**
 * The weight to store for a number entered in this unit. Returns [replacing] when the number shown
 * for it was not changed.
 */
fun WeightUnit.toKilograms(value: Double, replacing: Double? = null): Double =
    when {
        replacing != null && WeightMath.areEqual(fromKilograms(replacing), value) -> replacing
        this == WeightUnit.kg -> value
        else -> value * KILOGRAMS_PER_POUND
    }

/**
 * Weight steps map to the usual step of the other unit instead of the exact equivalent: 2.5 kg and
 * 5 lb, 1.25 kg and 2.5 lb.
 */
fun WeightUnit.stepFromKilograms(step: Double): Double =
    if (this == WeightUnit.kg) step else step * 2

/** Reverses [stepFromKilograms]. */
fun WeightUnit.stepToKilograms(step: Double): Double = if (this == WeightUnit.kg) step else step / 2

/** This variant with step, base weight and fixed weights as numbers in [unit]. */
fun Variant.expressedIn(unit: WeightUnit): Variant {
    val hasPoundEntry = availableWeights?.any { WeightUnit.entryUnit(it) == WeightUnit.lb } == true
    if (unit == WeightUnit.kg && !hasPoundEntry) return this
    return copy(
        weightStep = weightStep?.let(unit::stepFromKilograms),
        baseWeight = normalizedBaseWeight?.let(unit::fromKilograms),
        availableWeights = WeightMath.sortedUnique(availableWeights?.map(unit::fromKilograms)),
    )
}

/**
 * Reverses [expressedIn]: this variant has numbers in [unit], the result has kilograms. Weights
 * that show the same number as in [original] keep their stored value.
 */
fun Variant.storedFrom(unit: WeightUnit, original: Variant? = null): Variant =
    copy(
        weightStep = weightStep?.let(unit::stepToKilograms),
        baseWeight = baseWeight?.let { unit.toKilograms(it, original?.normalizedBaseWeight) },
        availableWeights =
            availableWeights?.map { original?.toKilograms(it, unit) ?: unit.toKilograms(it) },
    )

/**
 * The weight to store for a number entered or suggested in [unit]. A fixed weight of the other unit
 * keeps its own value, and so does [replacing] when the number shown for it was not changed.
 */
fun Variant.toKilograms(value: Double, unit: WeightUnit, replacing: Double? = null): Double {
    val fixed = availableWeights?.firstOrNull {
        WeightUnit.entryUnit(it) != unit && WeightMath.areEqual(unit.fromKilograms(it), value)
    }
    return unit.toKilograms(value, replacing ?: fixed)
}

/**
 * A stored weight as a number in [unit] that can be loaded there. A weight entered in the other
 * unit moves to the nearest step or fixed weight, so 80 kg counts as 175 lb with a step of 5 lb.
 */
fun Variant.loadableValue(kilograms: Double, unit: WeightUnit): Double {
    val shown = unit.fromKilograms(kilograms)
    if (kilograms <= 0 || WeightUnit.entryUnit(kilograms) == unit) return shown
    val variant = expressedIn(unit)
    val fixed = variant.normalizedAvailableWeights
    val step = variant.weightStep ?: if (unit == WeightUnit.kg) 0.5 else 1.0
    val nearest = WeightMath.roundToNearest(shown, step, fixed) ?: return step
    return if (nearest > 0 || fixed != null) nearest else step
}

/** [sets] with weights as loadable numbers in [unit], for comparisons and suggestions. */
internal fun Variant.loadableSets(sets: List<WorkoutSet>, unit: WeightUnit): List<WorkoutSet> =
    sets.map { set ->
        set.copy(weight = set.weight?.let { loadableValue(it, unit) })
    }

/** The unit of the gym, or the default unit without a gym or without an own unit. */
fun GymDataSnapshot.weightUnitForGym(gymId: UUID?): WeightUnit =
    gyms.firstOrNull { it.id == gymId }?.weightUnit ?: weightUnit

/** The unit all gyms of the variant share, otherwise the default unit. */
fun GymDataSnapshot.weightUnitForVariant(variant: Variant): WeightUnit {
    if (variant.gymAvailability != GymAvailability.selectedGyms) return weightUnit
    return gyms
        .filter { it.id in variant.gymIds }
        .map { it.weightUnit ?: weightUnit }
        .distinct()
        .singleOrNull() ?: weightUnit
}

/** Converts data of older versions, whose numbers are in [unit], to kilograms. */
fun GymDataSnapshot.convertedToKilograms(unit: WeightUnit): GymDataSnapshot {
    if (unit == WeightUnit.kg) return this
    return copy(
        gyms =
            gyms.map { gym ->
                gym.copy(
                    plateSets =
                        gym.plateSets.map { set ->
                            set.copy(
                                plates =
                                    set.plates.map { it.copy(weight = unit.toKilograms(it.weight)) }
                            )
                        }
                )
            },
        variants = variants.map { it.storedFrom(unit) },
        sessions =
            sessions.map { session ->
                session.copy(
                    exercises =
                        session.exercises.map { exercise ->
                            exercise.copy(
                                sets =
                                    exercise.sets.map { set ->
                                        set.copy(weight = set.weight?.let { unit.toKilograms(it) })
                                    }
                            )
                        }
                )
            },
        bodyWeights = bodyWeights.map { it.copy(weight = unit.toKilograms(it.weight)) },
    )
}

/**
 * Prepares an import into [existing]: the default unit is only taken over when nothing was logged
 * yet. Otherwise gyms that followed the incoming default unit keep it as their own.
 */
fun GymDataSnapshot.adaptingWeightUnitTo(existing: GymDataSnapshot): GymDataSnapshot {
    if (existing.sessions.isEmpty() || existing.weightUnit == weightUnit) return this
    return copy(
        weightUnit = existing.weightUnit,
        gyms = gyms.map { it.copy(weightUnit = it.weightUnit ?: weightUnit) },
    )
}
