package at.leonhorner.justanothergymapp.ui.bodyweight

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.MonitorWeight
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.BodyWeightEntry
import at.leonhorner.justanothergymapp.core.model.BodyWeightLog
import at.leonhorner.justanothergymapp.core.model.BodyWeightPeriod
import at.leonhorner.justanothergymapp.core.model.BodyWeightSource
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.ui.components.ChartDateAxis
import at.leonhorner.justanothergymapp.ui.components.GymEmptyStateCard
import at.leonhorner.justanothergymapp.ui.components.GymFullScreenSheet
import at.leonhorner.justanothergymapp.ui.components.GymListRow
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymSectionDivider
import at.leonhorner.justanothergymapp.ui.components.GymSegmentedSelector
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

/** Chart and list of all body weight entries. Tapping one changes or deletes it. */
@Composable
fun BodyWeightScreen(store: GymStore, onDismiss: () -> Unit) {
    val state by store.state.collectAsState()
    val entries =
        remember(state.snapshot.bodyWeights) {
            state.snapshot.bodyWeights.sortedByDescending { it.measuredAt }
        }
    var editedEntry by remember { mutableStateOf<BodyWeightEntry?>(null) }
    var isAdding by remember { mutableStateOf(false) }

    GymFullScreenSheet(
        title = stringResource(R.string.body_weight_title),
        onDismiss = onDismiss,
        actions = {
            IconButton(onClick = { isAdding = true }) {
                Icon(
                    Icons.Filled.Add,
                    contentDescription = stringResource(R.string.body_weight_add),
                )
            }
        },
    ) { innerPadding ->
        if (entries.isEmpty()) {
            GymEmptyStateCard(
                icon = Icons.Filled.MonitorWeight,
                title = stringResource(R.string.body_weight_empty_title),
                subtitle = stringResource(R.string.body_weight_empty_subtitle),
                actionLabel = stringResource(R.string.body_weight_add),
                onAction = { isAdding = true },
                modifier = Modifier.fillMaxSize().padding(innerPadding),
            )
        } else {
            LazyColumn(
                modifier = Modifier.fillMaxSize().padding(innerPadding),
                contentPadding = PaddingValues(16.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp),
            ) {
                item { DevelopmentCard(store, entries, state.weightUnit) }
                item {
                    GymSectionCard(
                        header = stringResource(R.string.body_weight_entries),
                        contentPadding = PaddingValues(0.dp),
                    ) {
                        entries.forEachIndexed { index, entry ->
                            if (index > 0) GymSectionDivider(inset = 16.dp, verticalPadding = 0.dp)
                            EntryRow(entry, state.weightUnit, onClick = { editedEntry = entry })
                        }
                    }
                }
            }
        }
    }

    if (isAdding) {
        BodyWeightEditorSheet(store = store, entry = null, onDismiss = { isAdding = false })
    }
    editedEntry?.let { entry ->
        BodyWeightEditorSheet(store = store, entry = entry, onDismiss = { editedEntry = null })
    }
}

@Composable
private fun DevelopmentCard(store: GymStore, entries: List<BodyWeightEntry>, unit: WeightUnit) {
    val resources = LocalResources.current
    var period by remember { mutableStateOf(BodyWeightPeriod.TWELVE_WEEKS) }
    val now = store.now()
    val shown = remember(entries, period, now) { BodyWeightLog.entries(entries, period, now) }
    val change = BodyWeightLog.change(entries, period, now)

    GymSectionCard {
        Text(
            text = AppFormatting.formatWeight(entries.first().weight, unit = unit),
            style = MaterialTheme.typography.headlineMedium.copy(fontWeight = FontWeight.Bold),
            color = MaterialTheme.colorScheme.primary,
        )
        if (change != null) {
            val label =
                when (period) {
                    BodyWeightPeriod.FOUR_WEEKS -> R.string.body_weight_change_4
                    BodyWeightPeriod.TWELVE_WEEKS -> R.string.body_weight_change_12
                    BodyWeightPeriod.ALL -> R.string.body_weight_change_all
                }
            Text(
                text = stringResource(label, AppFormatting.formatWeightChange(change, unit)),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        Spacer(Modifier.height(12.dp))
        GymSegmentedSelector(
            options = BodyWeightPeriod.entries,
            selected = period,
            labelFor = {
                resources.getString(
                    when (it) {
                        BodyWeightPeriod.FOUR_WEEKS -> R.string.stats_period_4_weeks
                        BodyWeightPeriod.TWELVE_WEEKS -> R.string.stats_period_12_weeks
                        BodyWeightPeriod.ALL -> R.string.body_weight_period_all
                    }
                )
            },
            onSelect = { period = it },
        )
        Spacer(Modifier.height(12.dp))
        if (shown.isEmpty()) {
            Text(
                text = stringResource(R.string.body_weight_period_empty),
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        } else {
            val lowest = AppFormatting.formatWeight(shown.minOf { it.weight }, unit = unit)
            val highest = AppFormatting.formatWeight(shown.maxOf { it.weight }, unit = unit)
            val description =
                stringResource(R.string.body_weight_chart, shown.size, lowest, highest)
            Row(
                modifier =
                    Modifier.fillMaxWidth().clearAndSetSemantics {
                        contentDescription = description
                    }
            ) {
                Column(modifier = Modifier.weight(1f)) {
                    BodyWeightLine(
                        shown,
                        showsPoints = true,
                        modifier = Modifier.fillMaxWidth().height(180.dp),
                    )
                    ChartDateAxis(shown.first().measuredAt, shown.last().measuredAt)
                }
                Column(
                    modifier = Modifier.height(180.dp).padding(start = 8.dp),
                    verticalArrangement =
                        if (lowest == highest) Arrangement.Center else Arrangement.SpaceBetween,
                    horizontalAlignment = Alignment.End,
                ) {
                    listOf(highest, lowest).distinct().forEach { label ->
                        Text(
                            text = label,
                            style = MaterialTheme.typography.labelSmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun EntryRow(entry: BodyWeightEntry, unit: WeightUnit, onClick: () -> Unit) {
    val measuredAt = entry.measuredAt.atZone(ZoneId.systemDefault())
    val time = DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).format(measuredAt)
    val origin =
        if (entry.source == BodyWeightSource.health)
            stringResource(R.string.body_weight_from_health)
        else null
    GymListRow(
        title = DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).format(measuredAt),
        subtitle = listOfNotNull(time, origin).joinToString(" · "),
        onClick = onClick,
        trailing = {
            Text(
                text = AppFormatting.formatWeight(entry.weight, unit = unit),
                style = MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.SemiBold),
            )
        },
    )
}
