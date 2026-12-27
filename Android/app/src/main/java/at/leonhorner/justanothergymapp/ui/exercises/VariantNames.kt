package at.leonhorner.justanothergymapp.ui.exercises

import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.data.AppFormatting

/** The gyms of [variant], separated by commas. */
@Composable
fun GymDataSnapshot.availabilityName(variant: Variant): String =
    if (variant.gymAvailability == GymAvailability.allGyms) {
        stringResource(R.string.variants_all_gyms)
    } else {
        gyms
            .filter { it.id in variant.gymIds }
            .joinToString(", ") { it.name }
            .ifEmpty { stringResource(R.string.variants_unassigned) }
    }

/** The equipment of [variant], with its gyms if another one of [variants] has the same. */
@Composable
fun GymDataSnapshot.distinctVariantName(
    variant: Variant,
    variants: List<Variant>,
    isGerman: Boolean = AppFormatting.isGermanLocale(),
): String {
    val equipment = AppFormatting.localizedEquipment(variant.equipment, isGerman)
    val isAmbiguous = variants.any { it.id != variant.id && it.equipment == variant.equipment }
    return if (isAmbiguous) "$equipment (${availabilityName(variant)})" else equipment
}
