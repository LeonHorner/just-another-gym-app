package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material3.Button
import androidx.compose.material3.Checkbox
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
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.PlanChange
import at.leonhorner.justanothergymapp.core.model.PlanUpdate
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.ui.components.GymFullScreenSheet
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymSectionDivider
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.UUID

/** Offers to take over the changes of the workout, and confirms it once the plan has them. */
@Composable
fun PlanUpdateCard(update: PlanUpdate, store: GymStore, onReview: () -> Unit) {
    val state by store.state.collectAsState()
    val plan = state.snapshot.plans.firstOrNull { it.id == update.planId } ?: return
    GymSectionCard {
        if (!update.isOpen(plan)) {
            Row(
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier.semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite },
            ) {
                Icon(Icons.Filled.CheckCircle, contentDescription = null, tint = MaterialTheme.colorScheme.primary)
                Text(stringResource(R.string.plan_update_done), style = MaterialTheme.typography.titleSmall)
            }
            return@GymSectionCard
        }
        Text(
            text = stringResource(R.string.plan_update_card_title),
            style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
        )
        Text(
            text = planChangeText(update.changes.first(), store).title +
                if (update.changes.size > 1) {
                    " " + pluralStringResource(R.plurals.plan_update_more, update.changes.size - 1, update.changes.size - 1)
                } else {
                    ""
                },
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.padding(top = 4.dp, bottom = 12.dp),
        )
        FilledTonalButton(onClick = onReview, modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp)) {
            Text(stringResource(R.string.plan_update_action))
        }
    }
}

/** Lists the changes of the workout. Only the checked ones become part of a new plan version. */
@Composable
fun PlanUpdateSheet(update: PlanUpdate, workoutDate: Instant, store: GymStore, onDismiss: () -> Unit) {
    var selectedIds by remember { mutableStateOf(update.changes.map { it.id }.toSet()) }
    val date = DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withZone(ZoneId.systemDefault()).format(workoutDate)
    val reason = stringResource(R.string.plan_update_reason, date)

    GymFullScreenSheet(
        title = stringResource(R.string.plan_update_action),
        onDismiss = onDismiss,
        closeLabel = stringResource(R.string.common_cancel),
        bottomBar = {
            Button(
                onClick = {
                    store.applyPlanUpdate(update, selectedIds, reason)
                    onDismiss()
                },
                enabled = update.changesDay(selectedIds),
                modifier = Modifier.fillMaxWidth().navigationBarsPadding().padding(16.dp).heightIn(min = 52.dp),
            ) {
                Text(
                    text = pluralStringResource(R.plurals.plan_update_apply, selectedIds.size, selectedIds.size),
                    fontWeight = FontWeight.SemiBold,
                )
            }
        },
    ) { innerPadding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize().padding(innerPadding),
            contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            item {
                Text(
                    text = stringResource(R.string.plan_update_intro, update.day.name),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            item {
                GymSectionCard(contentPadding = PaddingValues(horizontal = 8.dp, vertical = 4.dp)) {
                    update.changes.forEachIndexed { index, change ->
                        if (index > 0) GymSectionDivider(verticalPadding = 0.dp)
                        PlanChangeRow(
                            text = planChangeText(change, store),
                            isSelected = change.id in selectedIds,
                            onChange = { isOn -> selectedIds = if (isOn) selectedIds + change.id else selectedIds - change.id },
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun PlanChangeRow(text: PlanChangeText, isSelected: Boolean, onChange: (Boolean) -> Unit) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        modifier = Modifier
            .fillMaxWidth()
            .toggleable(value = isSelected, role = Role.Checkbox, onValueChange = onChange)
            .heightIn(min = 56.dp)
            .padding(horizontal = 8.dp, vertical = 10.dp),
    ) {
        Checkbox(checked = isSelected, onCheckedChange = null)
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(text.title, style = MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.SemiBold))
            if (text.detail != null) {
                Text(text.detail, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    }
}

private data class PlanChangeText(val title: String, val detail: String?)

@Composable
private fun planChangeText(change: PlanChange, store: GymStore): PlanChangeText {
    val state by store.state.collectAsState()
    fun name(id: UUID) = state.snapshot.exercises.firstOrNull { it.id == id }?.name ?: "—"
    return when (val kind = change.kind) {
        is PlanChange.Kind.Substituted -> PlanChangeText(
            stringResource(R.string.plan_update_substituted, name(kind.newExerciseId), name(kind.oldExerciseId)),
            stringResource(R.string.plan_update_substituted_detail),
        )
        is PlanChange.Kind.WorkingSets -> PlanChangeText(
            pluralStringResource(R.plurals.plan_update_sets, kind.old, name(kind.exerciseId), kind.new, kind.old),
            null,
        )
        is PlanChange.Kind.Added -> PlanChangeText(
            stringResource(R.string.plan_update_added, name(kind.exercise.exerciseId)),
            pluralStringResource(
                R.plurals.plan_update_added_detail,
                kind.exercise.sets,
                kind.exercise.sets,
                AppFormatting.formatRepRange(kind.exercise.repRange),
            ),
        )
        is PlanChange.Kind.Removed -> PlanChangeText(stringResource(R.string.plan_update_removed, name(kind.exerciseId)), null)
        is PlanChange.Kind.Order -> PlanChangeText(
            stringResource(R.string.plan_update_order),
            kind.exerciseIds.joinToString(", ", transform = ::name),
        )
        is PlanChange.Kind.Supersets -> if (kind.groups.isEmpty()) {
            PlanChangeText(stringResource(R.string.plan_update_supersets_split), null)
        } else {
            PlanChangeText(
                stringResource(R.string.plan_update_supersets),
                kind.groups.joinToString("\n") { group -> group.joinToString(" + ", transform = ::name) },
            )
        }
    }
}
