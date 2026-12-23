package at.leonhorner.justanothergymapp.ui.components

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Loop
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.PlanCycleStatus

/** Cycle number with the progress in days, for example "Cycle 3 of 8 · 1 of 4 days done". */
@Composable
fun CycleProgress(cycle: PlanCycleStatus, modifier: Modifier = Modifier) {
    val duration = cycle.durationCycles
    Column(modifier = modifier) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(
                Icons.Filled.Loop,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.size(16.dp),
            )
            Spacer(Modifier.width(6.dp))
            Text(
                text = if (duration == null || cycle.isDurationCompleted) {
                    stringResource(R.string.plans_cycle_progress, cycle.number, cycle.finishedDayCount, cycle.totalDayCount)
                } else {
                    stringResource(
                        R.string.plans_cycle_progress_of,
                        cycle.number,
                        duration,
                        cycle.finishedDayCount,
                        cycle.totalDayCount,
                    )
                },
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        if (cycle.isDurationCompleted) {
            Text(
                text = stringResource(R.string.plans_duration_completed),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurface,
                modifier = Modifier.padding(top = 4.dp),
            )
        }
    }
}
