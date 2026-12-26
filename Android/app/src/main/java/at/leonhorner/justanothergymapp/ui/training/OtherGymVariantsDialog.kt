package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Gym
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.data.AppFormatting

/**
 * Lists variants that the gym of the workout does not have yet. Names their gyms first, because the
 * equipment is often the same everywhere.
 */
@Composable
fun OtherGymVariantsDialog(
    variants: List<Variant>,
    gyms: List<Gym>,
    workoutGymName: String,
    onChoose: (Variant) -> Unit,
    onDismiss: () -> Unit,
) {
    val isGerman = AppFormatting.isGermanLocale()
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.workout_other_gyms)) },
        text = {
            Column(
                verticalArrangement = Arrangement.spacedBy(8.dp),
                modifier = Modifier.verticalScroll(rememberScrollState()),
            ) {
                Text(stringResource(R.string.workout_other_gyms_message, workoutGymName))
                variants.forEach { variant ->
                    val gymNames = gyms.filter { it.id in variant.gymIds }.joinToString { it.name }
                    val equipment = AppFormatting.localizedEquipment(variant.equipment, isGerman)
                    val weightKind = AppFormatting.weightKindLabel(variant.weightKind, isGerman)
                    FilledTonalButton(
                        onClick = { onChoose(variant) },
                        modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp),
                    ) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                gymNames.ifEmpty { stringResource(R.string.variants_unassigned) },
                                style = MaterialTheme.typography.titleSmall,
                            )
                            Text(
                                "$equipment · $weightKind",
                                style = MaterialTheme.typography.bodySmall,
                            )
                        }
                    }
                }
            }
        },
        confirmButton = {
            TextButton(onClick = onDismiss) { Text(stringResource(R.string.common_cancel)) }
        },
    )
}
