package at.leonhorner.justanothergymapp.ui.health

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.annotation.StringRes
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.health.HealthConnect
import at.leonhorner.justanothergymapp.health.HealthFeature
import at.leonhorner.justanothergymapp.health.HealthProblem
import at.leonhorner.justanothergymapp.health.HealthSync
import at.leonhorner.justanothergymapp.ui.bodyweight.DeleteButton
import at.leonhorner.justanothergymapp.ui.bodyweight.LocalTracksBodyWeight
import at.leonhorner.justanothergymapp.ui.components.GymFullScreenSheet
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymSectionDivider

/** Switches for Health Connect. Each one asks only for its own permission. */
@Composable
fun HealthSettingsSheet(health: HealthSync, hasBodyWeight: Boolean, onDismiss: () -> Unit) {
    val state by health.state.collectAsState()
    val tracksBodyWeight = LocalTracksBodyWeight.current
    var asksAboutRecordsOf by rememberSaveable { mutableStateOf<HealthFeature?>(null) }
    var requested by rememberSaveable { mutableStateOf<HealthFeature?>(null) }
    val permissionLauncher =
        rememberLauncherForActivityResult(HealthConnect.permissionContract()) {
            requested?.let(health::turnOn)
            requested = null
        }
    val toggle = { feature: HealthFeature, isOn: Boolean ->
        if (!isOn && health.hasRecords(feature)) {
            asksAboutRecordsOf = feature
        } else if (!isOn) {
            health.turnOff(feature)
        } else if (health.checkAvailability() == null) {
            requested = feature
            permissionLauncher.launch(setOf(HealthConnect.permission(feature)))
        }
    }

    asksAboutRecordsOf?.let { feature ->
        TurnOffFeatureDialog(
            feature = feature,
            onConfirm = { deletesRecords ->
                health.turnOff(feature, deletesRecords)
                asksAboutRecordsOf = null
            },
            onDismiss = { asksAboutRecordsOf = null },
        )
    }

    GymFullScreenSheet(title = stringResource(R.string.health_title), onDismiss = onDismiss) {
        innerPadding ->
        Column(
            modifier =
                Modifier.verticalScroll(rememberScrollState()).padding(innerPadding).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            state.problem?.let { problem ->
                GymSectionCard(contentPadding = PaddingValues(0.dp)) { ProblemRow(problem) }
            }
            GymSectionCard(
                header = stringResource(R.string.health_section_workouts),
                contentPadding = PaddingValues(0.dp),
            ) {
                FeatureRow(
                    title = R.string.health_workouts,
                    hint = R.string.health_workouts_hint,
                    isOn = HealthFeature.WORKOUTS in state.enabled,
                    onToggle = { toggle(HealthFeature.WORKOUTS, it) },
                )
                if (tracksBodyWeight && HealthFeature.WORKOUTS in state.enabled) {
                    GymSectionDivider(inset = 16.dp, verticalPadding = 0.dp)
                    FeatureRow(
                        title = R.string.health_calories,
                        hint =
                            if (hasBodyWeight) R.string.health_calories_hint
                            else R.string.health_calories_no_weight,
                        isOn = HealthFeature.CALORIES in state.enabled,
                        onToggle = { toggle(HealthFeature.CALORIES, it) },
                    )
                }
            }
            if (tracksBodyWeight) {
                GymSectionCard(
                    header = stringResource(R.string.body_weight_title),
                    contentPadding = PaddingValues(0.dp),
                ) {
                    FeatureRow(
                        title = R.string.health_read_weight,
                        isOn = HealthFeature.READ_BODY_WEIGHT in state.enabled,
                        onToggle = { toggle(HealthFeature.READ_BODY_WEIGHT, it) },
                    )
                    GymSectionDivider(inset = 16.dp, verticalPadding = 0.dp)
                    FeatureRow(
                        title = R.string.health_write_weight,
                        isOn = HealthFeature.WRITE_BODY_WEIGHT in state.enabled,
                        onToggle = { toggle(HealthFeature.WRITE_BODY_WEIGHT, it) },
                    )
                }
            }
            Text(
                text = stringResource(R.string.health_footer),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(horizontal = 16.dp),
            )
        }
    }
}

/** Asks what happens to the records in Health Connect. [onConfirm] gets whether to delete them. */
@Composable
private fun TurnOffFeatureDialog(
    feature: HealthFeature,
    onConfirm: (Boolean) -> Unit,
    onDismiss: () -> Unit,
) {
    val (title, message) =
        when (feature) {
            HealthFeature.CALORIES ->
                R.string.health_calories_off_title to R.string.health_calories_off_message
            HealthFeature.WRITE_BODY_WEIGHT ->
                R.string.health_write_weight_off_title to R.string.health_write_weight_off_message
            HealthFeature.WORKOUTS,
            HealthFeature.READ_BODY_WEIGHT ->
                R.string.health_workouts_off_title to R.string.health_workouts_off_message
        }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(title)) },
        text = { Text(stringResource(message)) },
        confirmButton = {
            Column(modifier = Modifier.fillMaxWidth(), horizontalAlignment = Alignment.End) {
                TextButton(onClick = { onConfirm(false) }) {
                    Text(stringResource(R.string.health_off_keep))
                }
                DeleteButton(R.string.health_off_delete) { onConfirm(true) }
                TextButton(onClick = onDismiss) { Text(stringResource(R.string.common_cancel)) }
            }
        },
    )
}

/** Tells after a workout that only the copy in Health Connect is missing. */
@Composable
fun HealthExportNotice(health: HealthSync) {
    val state by health.state.collectAsState()
    if (state.problem == null || HealthFeature.WORKOUTS !in state.enabled) return
    Text(
        text = stringResource(R.string.health_notice_saved_only),
        style = MaterialTheme.typography.bodySmall,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
}

@Composable
private fun FeatureRow(
    @StringRes title: Int,
    isOn: Boolean,
    onToggle: (Boolean) -> Unit,
    @StringRes hint: Int? = null,
) {
    Row(
        modifier =
            Modifier.fillMaxWidth()
                .toggleable(value = isOn, role = Role.Switch, onValueChange = onToggle)
                .heightIn(min = 56.dp)
                .padding(horizontal = 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Column(modifier = Modifier.weight(1f)) {
            Text(stringResource(title), style = MaterialTheme.typography.bodyLarge)
            if (hint != null) {
                Text(
                    text = stringResource(hint),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
        Switch(checked = isOn, onCheckedChange = null)
    }
}

@Composable
private fun ProblemRow(problem: HealthProblem) {
    val context = LocalContext.current
    Column(
        modifier =
            Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 14.dp, bottom = 6.dp)
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Icon(
                Icons.Filled.Warning,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.error,
            )
            Text(
                text =
                    stringResource(
                        when (problem) {
                            HealthProblem.UNSUPPORTED -> R.string.health_problem_unsupported
                            HealthProblem.NEEDS_INSTALL -> R.string.health_problem_install
                            HealthProblem.DENIED -> R.string.health_problem_denied
                            HealthProblem.FAILED -> R.string.health_problem_failed
                        }
                    ),
                style = MaterialTheme.typography.bodyMedium,
            )
        }
        when (problem) {
            HealthProblem.DENIED ->
                TextButton(onClick = { context.open(HealthConnect.settingsIntent()) }) {
                    Text(stringResource(R.string.health_open_settings))
                }
            HealthProblem.NEEDS_INSTALL ->
                TextButton(onClick = { context.open(HealthConnect.installIntent()) }) {
                    Text(stringResource(R.string.health_install))
                }
            HealthProblem.UNSUPPORTED,
            HealthProblem.FAILED -> Unit
        }
    }
}

private fun Context.open(intent: Intent) {
    try {
        startActivity(intent)
    } catch (_: ActivityNotFoundException) {
        // Some devices have neither a store nor the settings page; the text above still says what
        // is missing.
    }
}
