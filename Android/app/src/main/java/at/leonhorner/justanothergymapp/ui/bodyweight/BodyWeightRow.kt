package at.leonhorner.justanothergymapp.ui.bodyweight

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.MonitorWeight
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.BodyWeightEntry
import at.leonhorner.justanothergymapp.core.model.BodyWeightLog
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.data.AppFormatting
import java.time.Instant
import java.time.ZoneId
import java.time.temporal.ChronoUnit

/** Latest body weight with its age. The whole row logs a new one. */
@Composable
internal fun BodyWeightRow(
    entries: List<BodyWeightEntry>,
    unit: WeightUnit,
    now: Instant,
    onLogWeight: () -> Unit,
) {
    val latest = remember(entries) { BodyWeightLog.latest(entries) }
    // The button moves below the weight when both do not fit side by side.
    FlowRow(
        modifier =
            Modifier.fillMaxWidth()
                .clip(MaterialTheme.shapes.small)
                .clickable(
                    role = Role.Button,
                    onClickLabel = stringResource(R.string.body_weight_add),
                    onClick = onLogWeight,
                )
                .heightIn(min = 48.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterVertically),
        itemVerticalAlignment = Alignment.CenterVertically,
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            modifier = Modifier.padding(end = 12.dp),
        ) {
            Icon(
                Icons.Filled.MonitorWeight,
                contentDescription = stringResource(R.string.body_weight_title),
                tint = MaterialTheme.colorScheme.primary,
            )
            if (latest == null) {
                Text(
                    text = stringResource(R.string.body_weight_title),
                    style = MaterialTheme.typography.titleMedium,
                )
            } else {
                Column {
                    Text(
                        text = AppFormatting.formatWeight(latest.weight, unit = unit),
                        style =
                            MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold),
                    )
                    Text(
                        text = bodyWeightAge(latest.measuredAt, now),
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
        }
        Surface(
            shape = MaterialTheme.shapes.extraLarge,
            color = MaterialTheme.colorScheme.secondaryContainer,
            contentColor = MaterialTheme.colorScheme.onSecondaryContainer,
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                modifier = Modifier.padding(horizontal = 14.dp, vertical = 8.dp),
            ) {
                Icon(Icons.Filled.Add, contentDescription = null, modifier = Modifier.size(18.dp))
                Text(
                    text = stringResource(R.string.body_weight_add_short),
                    style = MaterialTheme.typography.labelLarge,
                )
            }
        }
    }
}

/** "Today", "Yesterday" or the number of calendar days since [measuredAt]. */
@Composable
private fun bodyWeightAge(measuredAt: Instant, now: Instant): String {
    val zone = ZoneId.systemDefault()
    val days =
        ChronoUnit.DAYS.between(
                measuredAt.atZone(zone).toLocalDate(),
                now.atZone(zone).toLocalDate(),
            )
            .toInt()
    return when {
        days <= 0 -> stringResource(R.string.body_weight_today)
        days == 1 -> stringResource(R.string.body_weight_yesterday)
        else -> pluralStringResource(R.plurals.body_weight_days_ago, days, days)
    }
}
