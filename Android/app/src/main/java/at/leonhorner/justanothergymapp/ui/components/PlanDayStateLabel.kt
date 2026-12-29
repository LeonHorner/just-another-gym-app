package at.leonhorner.justanothergymapp.ui.components

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowForward
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.PlayCircle
import androidx.compose.material.icons.filled.SkipNext
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.PlanDayState

/** Icon and text for the state of a day in the current cycle. Open days have no label. */
@Composable
fun PlanDayStateLabel(state: PlanDayState) {
    val (icon, label) =
        when (state) {
            PlanDayState.TRAINED -> Icons.Filled.CheckCircle to R.string.plans_day_done
            PlanDayState.SKIPPED -> Icons.Filled.SkipNext to R.string.workout_skipped
            PlanDayState.NEXT -> Icons.AutoMirrored.Filled.ArrowForward to R.string.plans_day_next
            PlanDayState.RUNNING -> Icons.Filled.PlayCircle to R.string.plans_day_running
            PlanDayState.OPEN -> return
        }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Icon(
            icon,
            contentDescription = null,
            tint = MaterialTheme.colorScheme.primary,
            modifier = Modifier.size(16.dp),
        )
        Text(
            stringResource(label),
            style = MaterialTheme.typography.labelMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
    }
}
