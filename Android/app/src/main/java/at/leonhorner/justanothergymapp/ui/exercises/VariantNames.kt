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

/**
 * Name or equipment of [variant], with its gyms if another one of [variants] is called the same.
 */
@Composable
fun GymDataSnapshot.distinctVariantName(
    variant: Variant,
    variants: List<Variant>,
    isGerman: Boolean = AppFormatting.isGermanLocale(),
): String {
    val name = AppFormatting.variantName(variant, isGerman)
    val isAmbiguous = variants.any {
        it.id != variant.id && AppFormatting.variantName(it, isGerman) == name
    }
    return if (isAmbiguous) "$name (${availabilityName(variant)})" else name
}
