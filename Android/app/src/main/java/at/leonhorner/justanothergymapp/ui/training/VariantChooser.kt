package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.UnfoldMore
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.text
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Gym
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.data.MainImage
import at.leonhorner.justanothergymapp.ui.exercises.MainImageThumbnail
import java.util.UUID

/** Shows the variant of an exercise and offers the others of the gym of the workout. */
@Composable
fun VariantChooser(
    variant: Variant?,
    /** A workout without a gym lists all machines, so their gyms are named as well. */
    hasGym: Boolean,
    gymName: String?,
    gyms: List<Gym>,
    matchingVariants: List<Variant>,
    otherGymVariants: List<Variant>,
    mediaStorage: LocalMediaStorage,
    mainImages: Map<UUID, MainImage>,
    onChoose: (Variant) -> Unit,
    onCreate: () -> Unit,
) {
    val isGerman = AppFormatting.isGermanLocale()
    var showVariantMenu by remember { mutableStateOf(false) }
    var showOtherGyms by remember { mutableStateOf(false) }
    if (showOtherGyms) {
        OtherGymVariantsDialog(
            variants = otherGymVariants,
            gyms = gyms,
            workoutGymName = gymName.orEmpty(),
            onChoose = {
                showOtherGyms = false
                onChoose(it)
            },
            onDismiss = { showOtherGyms = false },
        )
    }
    Box {
        FilledTonalButton(
            onClick = { showVariantMenu = true },
            contentPadding = PaddingValues(start = 16.dp, end = 10.dp),
        ) {
            Text(
                variant?.let {
                    AppFormatting.variantName(it, isGerman)
                } ?: stringResource(R.string.workout_choose_variant)
            )
            Icon(
                Icons.Filled.UnfoldMore,
                contentDescription = null,
                modifier = Modifier.padding(start = 4.dp).size(16.dp),
            )
        }
        DropdownMenu(
            expanded = showVariantMenu,
            onDismissRequest = { showVariantMenu = false },
        ) {
            matchingVariants.forEach { v ->
                DropdownMenuItem(
                    text = {
                        VariantMenuText(
                            v,
                            gyms = gyms.takeIf { !hasGym },
                        )
                    },
                    leadingIcon =
                        mainImages[v.id]?.let {
                            { MainImageThumbnail(mediaStorage, it, size = 40.dp) }
                        },
                    onClick = {
                        showVariantMenu = false
                        onChoose(v)
                    },
                )
            }
            if (otherGymVariants.isNotEmpty()) {
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.workout_other_gyms)) },
                    trailingIcon = {
                        Icon(
                            Icons.AutoMirrored.Filled.KeyboardArrowRight,
                            contentDescription = null,
                        )
                    },
                    onClick = {
                        showVariantMenu = false
                        showOtherGyms = true
                    },
                )
            }
            DropdownMenuItem(
                text = {
                    Text(
                        if (gymName != null)
                            stringResource(
                                R.string.workout_create_variant_gym,
                                gymName,
                            )
                        else stringResource(R.string.variants_add)
                    )
                },
                leadingIcon = {
                    Icon(
                        Icons.Filled.Add,
                        contentDescription = null,
                    )
                },
                onClick = {
                    showVariantMenu = false
                    onCreate()
                },
            )
        }
    }
}

/** The gyms tell machines of the same kind apart. */
@Composable
private fun VariantMenuText(variant: Variant, gyms: List<Gym>?) {
    Column {
        Text(AppFormatting.variantName(variant, AppFormatting.isGermanLocale()))
        if (gyms != null) {
            val names = gyms.filter { it.id in variant.gymIds }.joinToString { it.name }
            Text(
                when {
                    variant.gymAvailability == GymAvailability.allGyms ->
                        stringResource(R.string.variants_all_gyms)
                    else -> names.ifEmpty { stringResource(R.string.variants_unassigned) }
                },
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}
