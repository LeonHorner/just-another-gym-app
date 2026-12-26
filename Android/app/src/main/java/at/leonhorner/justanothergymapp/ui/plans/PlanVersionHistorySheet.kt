package at.leonhorner.justanothergymapp.ui.plans

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.core.model.supersetLabels
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.ui.components.GymFullScreenSheet
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymTagPill
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

@Composable
fun PlanVersionHistorySheet(
    plan: Plan,
    exercises: List<Exercise>,
    onDismiss: () -> Unit,
) {
    val exerciseById = exercises.associateBy { it.id }
    val dateFormatter =
        DateTimeFormatter.ofLocalizedDateTime(FormatStyle.MEDIUM, FormatStyle.SHORT)
            .withZone(ZoneId.systemDefault())
    val orderedVersions = plan.versions.sortedByDescending { it.createdAt }
    val latestId = plan.latestVersion?.id

    GymFullScreenSheet(
        title = "${plan.name} · ${stringResource(R.string.plans_history)}",
        onDismiss = onDismiss,
    ) { innerPadding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize().padding(innerPadding),
            contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            itemsIndexed(orderedVersions, key = { _, version -> version.id }) { index, version ->
                GymSectionCard {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                    ) {
                        Text(
                            text =
                                stringResource(
                                    R.string.plans_version_number,
                                    orderedVersions.size - index,
                                ),
                            style =
                                MaterialTheme.typography.titleSmall.copy(
                                    fontWeight = FontWeight.SemiBold
                                ),
                        )
                        if (version.id == latestId) {
                            GymTagPill(text = stringResource(R.string.plans_latest_badge))
                        }
                    }
                    Text(
                        text = dateFormatter.format(version.createdAt),
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    if (!version.reason.isNullOrBlank()) {
                        Spacer(Modifier.height(4.dp))
                        Text(
                            text = version.reason!!,
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                    version.days.forEach { day ->
                        Spacer(Modifier.height(10.dp))
                        Text(
                            text = day.name,
                            style =
                                MaterialTheme.typography.labelLarge.copy(
                                    fontWeight = FontWeight.SemiBold
                                ),
                        )
                        val labels = day.exercises.supersetLabels()
                        day.exercises.forEachIndexed { idx, ex ->
                            val name = exerciseById[ex.exerciseId]?.name ?: "—"
                            val warmUps =
                                if (ex.warmUpSets > 0)
                                    " · " +
                                        pluralStringResource(
                                            R.plurals.plans_warmup_sets_count,
                                            ex.warmUpSets,
                                            ex.warmUpSets,
                                        )
                                else ""
                            Text(
                                text =
                                    "${labels[idx]}. $name · ${ex.sets}×${AppFormatting.formatRepRange(ex.repRange)}$warmUps",
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                    }
                }
            }
        }
    }
}
