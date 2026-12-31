package at.leonhorner.justanothergymapp.ui.components

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R

/**
 * Chooses between an inherited rest and an own one, which is then set in steps. [inheritedLabel]
 * names where the rest comes from without an own one, including its value. [seconds] is the own
 * rest; null follows the inherited one.
 */
@Composable
fun RestChoice(
    inheritedLabel: String,
    inheritedSeconds: Int,
    seconds: Int?,
    onChange: (Int?) -> Unit,
) {
    Column {
        FlowRow(
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            itemVerticalAlignment = Alignment.CenterVertically,
        ) {
            Text(stringResource(R.string.rest_label))
            GymFilterChip(
                selected = seconds == null,
                onClick = { onChange(null) },
                label = { Text(inheritedLabel) },
            )
            GymFilterChip(
                selected = seconds != null,
                onClick = { if (seconds == null) onChange(inheritedSeconds) },
                label = { Text(stringResource(R.string.rest_own)) },
            )
        }
        if (seconds != null) RestStepper(seconds, onChange)
    }
}

/** Sets a rest in steps of 15 seconds. */
@Composable
fun RestStepper(seconds: Int, onChange: (Int) -> Unit) {
    StepperRow(
        label = stringResource(R.string.workout_target_rest, seconds),
        value = seconds,
        range = 0..600,
        step = 15,
        onChange = onChange,
    )
}
