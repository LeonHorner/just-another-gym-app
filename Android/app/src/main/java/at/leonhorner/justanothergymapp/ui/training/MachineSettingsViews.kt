package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Tune
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.data.AppFormatting

/** Shows the machine settings of a variant, or offers to add them. Tapping edits them. */
@Composable
fun MachineSettingsRow(settings: String, onEdit: () -> Unit) {
    val colors = MaterialTheme.colorScheme
    val isEmpty = settings.isBlank()
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        modifier =
            Modifier.clip(MaterialTheme.shapes.small)
                .clickable(
                    role = Role.Button,
                    onClickLabel = stringResource(R.string.workout_settings_edit),
                    onClick = onEdit,
                )
                .heightIn(min = 48.dp),
    ) {
        Icon(
            Icons.Filled.Tune,
            contentDescription = null,
            tint = if (isEmpty) colors.primary else colors.onSurfaceVariant,
            modifier = Modifier.size(18.dp),
        )
        if (isEmpty) {
            Text(
                stringResource(R.string.workout_settings_add),
                style = MaterialTheme.typography.labelLarge,
                color = colors.primary,
            )
        } else {
            Text(
                settings,
                style = MaterialTheme.typography.bodyMedium,
                modifier = Modifier.weight(1f, fill = false),
            )
            Icon(
                Icons.Filled.Edit,
                contentDescription = null,
                tint = colors.primary,
                modifier = Modifier.size(16.dp),
            )
        }
    }
}

/** Edits the machine settings of a variant without leaving the workout. */
@Composable
fun MachineSettingsDialog(
    variant: Variant,
    exerciseName: String?,
    isGerman: Boolean,
    onSave: (String) -> Unit,
    onDismiss: () -> Unit,
) {
    var value by remember {
        mutableStateOf(TextFieldValue(variant.settings, TextRange(variant.settings.length)))
    }
    val focusRequester = remember { FocusRequester() }
    LaunchedEffect(Unit) { focusRequester.requestFocus() }

    AlertDialog(
        onDismissRequest = onDismiss,
        // A tap next to the dialog must not throw away typed text.
        properties = DialogProperties(dismissOnClickOutside = value.text == variant.settings),
        title = { Text(stringResource(R.string.workout_settings_title)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(
                    listOfNotNull(
                            exerciseName,
                            AppFormatting.localizedEquipment(variant.equipment, isGerman),
                        )
                        .joinToString(" · ")
                )
                OutlinedTextField(
                    value = value,
                    onValueChange = { value = it },
                    label = { Text(stringResource(R.string.workout_settings_placeholder)) },
                    maxLines = 5,
                    modifier = Modifier.fillMaxWidth().focusRequester(focusRequester),
                )
                Text(
                    stringResource(R.string.workout_settings_hint),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        },
        confirmButton = {
            Button(onClick = { onSave(value.text) }) { Text(stringResource(R.string.common_save)) }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text(stringResource(R.string.common_cancel)) }
        },
    )
}
