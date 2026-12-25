package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.FilledTonalIconButton
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.training.ActiveExerciseItem

/** Changes the target repetitions and the rest of an exercise for the running workout only. */
@Composable
fun TargetDialog(item: ActiveExerciseItem, onSave: (RepRange, Int) -> Unit, onDismiss: () -> Unit) {
    var minReps by remember { mutableIntStateOf(item.repRange.min) }
    var maxReps by remember { mutableIntStateOf(item.repRange.max) }
    var rest by remember { mutableIntStateOf(item.restSeconds) }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.workout_target_title)) },
        text = {
            Column(
                verticalArrangement = Arrangement.spacedBy(8.dp),
                modifier = Modifier.verticalScroll(rememberScrollState()),
            ) {
                StepperRow(
                    stringResource(R.string.workout_target_min, minReps),
                    minReps,
                    1..50,
                    1,
                ) {
                    minReps = it
                    maxReps = maxOf(maxReps, it)
                }
                StepperRow(
                    stringResource(R.string.workout_target_max, maxReps),
                    maxReps,
                    1..50,
                    1,
                ) {
                    maxReps = it
                    minReps = minOf(minReps, it)
                }
                StepperRow(stringResource(R.string.workout_target_rest, rest), rest, 0..600, 15) {
                    rest = it
                }
                Text(
                    stringResource(R.string.workout_target_hint),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        },
        confirmButton = {
            Button(onClick = { onSave(RepRange(minReps, maxReps), rest) }) {
                Text(stringResource(R.string.common_save))
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text(stringResource(R.string.common_cancel)) }
        },
    )
}

@Composable
private fun StepperRow(
    label: String,
    value: Int,
    range: IntRange,
    step: Int,
    onChange: (Int) -> Unit,
) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(label, modifier = Modifier.weight(1f))
        FilledTonalIconButton(
            enabled = value > range.first,
            onClick = { onChange((value - step).coerceIn(range)) },
        ) {
            Icon(
                Icons.Filled.Remove,
                contentDescription = stringResource(R.string.common_decrease, label),
            )
        }
        FilledTonalIconButton(
            enabled = value < range.last,
            onClick = { onChange((value + step).coerceIn(range)) },
        ) {
            Icon(
                Icons.Filled.Add,
                contentDescription = stringResource(R.string.common_increase, label),
            )
        }
    }
}
