package at.leonhorner.justanothergymapp.ui.components

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material3.FilledTonalIconButton
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R

/** Changes a number in steps. [label] contains the value. */
@Composable
fun StepperRow(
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
