package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import at.leonhorner.justanothergymapp.R

/** Asks whether the sets already logged were done with the newly chosen variant as well. */
@Composable
fun SwitchVariantDialog(
    currentEquipment: String,
    onSwitch: (includesLoggedSets: Boolean) -> Unit,
    onDismiss: () -> Unit,
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.workout_switch_variant_title)) },
        text = { Text(stringResource(R.string.workout_switch_variant_message, currentEquipment)) },
        confirmButton = {
            Column(horizontalAlignment = Alignment.End, modifier = Modifier.fillMaxWidth()) {
                Button(onClick = { onSwitch(false) }, modifier = Modifier.fillMaxWidth()) {
                    Text(stringResource(R.string.workout_switch_variant_next))
                }
                FilledTonalButton(
                    onClick = { onSwitch(true) },
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Text(stringResource(R.string.workout_switch_variant_all))
                }
                TextButton(onClick = onDismiss) { Text(stringResource(R.string.common_cancel)) }
            }
        },
    )
}
