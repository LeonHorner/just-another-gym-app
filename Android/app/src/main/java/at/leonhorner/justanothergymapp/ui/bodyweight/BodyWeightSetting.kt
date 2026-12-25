package at.leonhorner.justanothergymapp.ui.bodyweight

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.MonitorWeight
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.data.AppPreferences
import at.leonhorner.justanothergymapp.health.HealthSync
import at.leonhorner.justanothergymapp.ui.components.GymIconBadge

/** Hides everything about body weight and stops exchanging it with Health Connect. */
internal fun turnOffBodyWeight(
    preferences: AppPreferences,
    health: HealthSync?,
    deletesHealthRecords: Boolean = false,
) {
    preferences.setTracksBodyWeight(false)
    health?.turnOffBodyWeight(deletesHealthRecords)
}

@Composable
internal fun BodyWeightSwitchRow(isOn: Boolean, onToggle: (Boolean) -> Unit) {
    Row(
        modifier =
            Modifier.fillMaxWidth()
                .toggleable(value = isOn, role = Role.Switch, onValueChange = onToggle)
                .heightIn(min = 56.dp)
                .padding(horizontal = 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        GymIconBadge(Icons.Filled.MonitorWeight)
        Column(modifier = Modifier.weight(1f)) {
            Text(
                stringResource(R.string.body_weight_setting),
                style = MaterialTheme.typography.bodyLarge,
            )
            Text(
                text = stringResource(R.string.body_weight_setting_hint),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        Switch(checked = isOn, onCheckedChange = null)
    }
}

/**
 * Asks what happens to the logged weights. [onConfirm] gets whether to delete them here and in
 * Health Connect.
 */
@Composable
internal fun TurnOffBodyWeightDialog(
    hasEntries: Boolean,
    canDeleteHealthRecords: Boolean,
    onConfirm: (deletesEntries: Boolean, deletesHealthRecords: Boolean) -> Unit,
    onDismiss: () -> Unit,
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.body_weight_off_title)) },
        text = {
            Text(
                if (hasEntries) {
                    listOfNotNull(
                            stringResource(R.string.body_weight_off_message),
                            stringResource(R.string.body_weight_off_health).takeIf {
                                canDeleteHealthRecords
                            },
                        )
                        .joinToString("\n\n")
                } else {
                    stringResource(R.string.body_weight_off_only_health)
                }
            )
        },
        confirmButton = {
            Column(modifier = Modifier.fillMaxWidth(), horizontalAlignment = Alignment.End) {
                TextButton(onClick = { onConfirm(false, false) }) {
                    Text(
                        stringResource(
                            if (hasEntries) R.string.body_weight_off_keep
                            else R.string.health_off_keep
                        )
                    )
                }
                if (hasEntries) {
                    DeleteButton(R.string.body_weight_off_delete) { onConfirm(true, false) }
                }
                if (canDeleteHealthRecords) {
                    val label =
                        if (hasEntries) R.string.body_weight_off_delete_health
                        else R.string.health_off_delete
                    DeleteButton(label) { onConfirm(hasEntries, true) }
                }
                TextButton(onClick = onDismiss) { Text(stringResource(R.string.common_cancel)) }
            }
        },
    )
}

@Composable
internal fun DeleteButton(label: Int, onClick: () -> Unit) {
    TextButton(onClick = onClick) {
        Text(
            stringResource(label),
            color = MaterialTheme.colorScheme.error,
            textAlign = TextAlign.End,
        )
    }
}
