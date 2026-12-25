package at.leonhorner.justanothergymapp.ui.bodyweight

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.MonitorWeight
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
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
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.BodyWeightLog
import at.leonhorner.justanothergymapp.core.model.BodyWeightPeriod
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.ui.components.GymIconBadge
import at.leonhorner.justanothergymapp.ui.components.GymListRow
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard

/**
 * Latest body weight with its development. Without entries only a short row that offers to log one.
 */
@Composable
fun BodyWeightCard(store: GymStore) {
    val state by store.state.collectAsState()
    val entries = state.snapshot.bodyWeights
    val latest = remember(entries) { BodyWeightLog.latest(entries) }
    var showsHistory by remember { mutableStateOf(false) }
    var showsEditor by remember { mutableStateOf(false) }

    if (latest == null) {
        GymSectionCard(contentPadding = PaddingValues(0.dp)) {
            GymListRow(
                title = stringResource(R.string.body_weight_add),
                subtitle = stringResource(R.string.body_weight_hint),
                onClick = { showsEditor = true },
                leading = { GymIconBadge(Icons.Filled.MonitorWeight) },
                trailing = {
                    Icon(
                        Icons.Filled.Add,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.primary,
                    )
                },
            )
        }
    } else {
        val now = store.now()
        val recent = BodyWeightLog.entries(entries, BodyWeightPeriod.TWELVE_WEEKS, now)
        val change = BodyWeightLog.change(entries, BodyWeightPeriod.TWELVE_WEEKS, now)
        GymSectionCard(onClick = { showsHistory = true }) {
            val addLabel = stringResource(R.string.body_weight_add)
            // The button moves below the title when both do not fit side by side.
            FlowRow(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                itemVerticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = stringResource(R.string.body_weight_title),
                    style =
                        MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold),
                    modifier = Modifier.padding(end = 12.dp),
                )
                FilledTonalButton(
                    onClick = { showsEditor = true },
                    modifier = Modifier.semantics { contentDescription = addLabel },
                ) {
                    Icon(Icons.Filled.Add, contentDescription = null)
                    Spacer(Modifier.width(6.dp))
                    Text(stringResource(R.string.body_weight_add_short))
                }
            }
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = AppFormatting.formatWeight(latest.weight, unit = state.weightUnit),
                        style =
                            MaterialTheme.typography.headlineMedium.copy(
                                fontWeight = FontWeight.Bold
                            ),
                        color = MaterialTheme.colorScheme.primary,
                    )
                    val changeText = change?.let {
                        stringResource(
                            R.string.body_weight_change_12,
                            AppFormatting.formatWeightChange(it, state.weightUnit),
                        )
                    }
                    Text(
                        text =
                            listOfNotNull(bodyWeightDay(latest.measuredAt, now), changeText)
                                .joinToString(" · "),
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
                if (recent.size > 1) {
                    BodyWeightLine(
                        recent,
                        showsPoints = false,
                        modifier = Modifier.width(120.dp).height(48.dp),
                    )
                }
            }
        }
    }

    if (showsHistory) {
        BodyWeightScreen(store = store, onDismiss = { showsHistory = false })
    }
    if (showsEditor) {
        BodyWeightEditorSheet(store = store, entry = null, onDismiss = { showsEditor = false })
    }
}
