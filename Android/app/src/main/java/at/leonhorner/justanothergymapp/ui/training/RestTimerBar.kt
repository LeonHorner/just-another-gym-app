package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Timer
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.training.RestTimerSnapshot
import at.leonhorner.justanothergymapp.training.RestTimerState
import at.leonhorner.justanothergymapp.ui.theme.GymThemeTokens

/**
 * Rest countdown, "Rest finished" state, or a button to start a rest manually. [manualRestSeconds]
 * is `null` while a manual rest is not offered.
 */
@Composable
fun RestTimerBar(
    snapshot: RestTimerSnapshot,
    manualRestSeconds: Int?,
    onStart: () -> Unit,
    onAdjust: (Int) -> Unit,
    onDismiss: () -> Unit,
) {
    when (snapshot.state) {
        is RestTimerState.Idle ->
            if (manualRestSeconds != null) {
                TextButton(
                    onClick = onStart,
                    modifier =
                        Modifier.fillMaxWidth().padding(horizontal = 16.dp).heightIn(min = 48.dp),
                ) {
                    Icon(Icons.Filled.Timer, contentDescription = null)
                    Spacer(Modifier.width(6.dp))
                    Text(
                        stringResource(
                            R.string.workout_start_rest,
                            AppFormatting.formatCountdown(manualRestSeconds),
                        )
                    )
                }
            }
        is RestTimerState.Running ->
            TimerSurface(
                icon = Icons.Filled.Timer,
                status = AppFormatting.formatCountdown(snapshot.remainingSeconds),
                containerColor = GymThemeTokens.SolidGreen,
                contentColor = Color.White,
                adjustments = listOf(-15, 15),
                dismissLabel = stringResource(R.string.workout_skip),
                onAdjust = onAdjust,
                onDismiss = onDismiss,
            )
        is RestTimerState.Finished ->
            TimerSurface(
                icon = Icons.Filled.CheckCircle,
                status = stringResource(R.string.workout_rest_finished),
                containerColor = MaterialTheme.colorScheme.surfaceContainerHigh,
                contentColor = MaterialTheme.colorScheme.onSurface,
                adjustments = listOf(15, 30),
                dismissLabel = stringResource(R.string.workout_dismiss),
                onAdjust = onAdjust,
                onDismiss = onDismiss,
                modifier = Modifier.attentionPulse(active = true),
                statusModifier = Modifier.semantics { liveRegion = LiveRegionMode.Assertive },
            )
    }
}

/**
 * One row when everything fits, otherwise the buttons wrap below the status so that it is never
 * truncated.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun TimerSurface(
    icon: ImageVector,
    status: String,
    containerColor: Color,
    contentColor: Color,
    adjustments: List<Int>,
    dismissLabel: String,
    onAdjust: (Int) -> Unit,
    onDismiss: () -> Unit,
    modifier: Modifier = Modifier,
    statusModifier: Modifier = Modifier,
) {
    val buttonColors = ButtonDefaults.textButtonColors(contentColor = contentColor)
    Surface(
        color = containerColor,
        contentColor = contentColor,
        shape = MaterialTheme.shapes.large,
        modifier =
            Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp).then(modifier),
    ) {
        FlowRow(
            modifier = Modifier.padding(horizontal = 12.dp, vertical = 4.dp),
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier.align(Alignment.CenterVertically).padding(vertical = 8.dp),
            ) {
                Icon(icon, contentDescription = null)
                Spacer(Modifier.width(6.dp))
                Text(
                    text = status,
                    style = MaterialTheme.typography.titleLarge,
                    modifier = statusModifier,
                )
            }
            FlowRow {
                adjustments.forEach { seconds ->
                    TextButton(onClick = { onAdjust(seconds) }, colors = buttonColors) {
                        Text(if (seconds < 0) "−${-seconds} s" else "+$seconds s")
                    }
                }
                IconButton(onClick = onDismiss) {
                    Icon(Icons.Filled.Close, contentDescription = dismissLabel)
                }
            }
        }
    }
}
