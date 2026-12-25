package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.PlanChange
import at.leonhorner.justanothergymapp.core.model.PlanUpdate
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.ui.components.GymConfirmDialog
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.UUID

/** Offers to take over the changes of the workout, and confirms it once the plan has them. */
@Composable
fun PlanUpdateCard(update: PlanUpdate, workoutDate: Instant, store: GymStore) {
    val state by store.state.collectAsState()
    var isConfirming by rememberSaveable { mutableStateOf(false) }
    val plan = state.snapshot.plans.firstOrNull { it.id == update.planId } ?: return
    if (!update.isOpen(plan)) {
        GymSectionCard {
            Row(
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                verticalAlignment = Alignment.CenterVertically,
                modifier =
                    Modifier.semantics(mergeDescendants = true) {
                        liveRegion = LiveRegionMode.Polite
                    },
            ) {
                Icon(
                    Icons.Filled.CheckCircle,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.primary,
                )
                Text(
                    stringResource(R.string.plan_update_done),
                    style = MaterialTheme.typography.titleSmall,
                )
            }
        }
        return
    }

    val changeTexts = update.changes.map { planChangeText(it, state.snapshot.exercises) }
    val moreCount = changeTexts.size - 1
    GymSectionCard {
        Text(
            text = stringResource(R.string.plan_update_card_title),
            style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
        )
        Text(
            text =
                if (moreCount == 0) {
                    changeTexts.first()
                } else {
                    pluralStringResource(
                        R.plurals.plan_update_more,
                        moreCount,
                        changeTexts.first(),
                        moreCount,
                    )
                },
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.padding(top = 4.dp, bottom = 12.dp),
        )
        FilledTonalButton(
            onClick = { isConfirming = true },
            modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp),
        ) {
            Text(stringResource(R.string.plan_update_action))
        }
    }

    if (isConfirming) {
        val date =
            DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM)
                .withZone(ZoneId.systemDefault())
                .format(workoutDate)
        val reason = stringResource(R.string.plan_update_reason, date)
        GymConfirmDialog(
            title = stringResource(R.string.plan_update_confirm_title),
            message =
                stringResource(
                    R.string.plan_update_confirm_message,
                    update.day.name,
                    changeTexts.joinToString("\n") { "• $it" },
                ),
            confirmLabel = stringResource(R.string.plan_update_action),
            cancelLabel = stringResource(R.string.common_cancel),
            isDestructive = false,
            onConfirm = {
                isConfirming = false
                store.applyPlanUpdate(update, reason)
            },
            onDismiss = { isConfirming = false },
        )
    }
}

/** Describes one change in the words of the plan, for example "Squat: 4 instead of 3 sets". */
@Composable
private fun planChangeText(change: PlanChange, exercises: List<Exercise>): String {
    fun name(id: UUID) = exercises.firstOrNull { it.id == id }?.name ?: "—"
    return when (change) {
        is PlanChange.Substituted ->
            stringResource(
                R.string.plan_update_substituted,
                name(change.newExerciseId),
                name(change.oldExerciseId),
            )
        is PlanChange.WorkingSets ->
            pluralStringResource(
                R.plurals.plan_update_sets,
                change.old,
                name(change.exerciseId),
                change.new,
                change.old,
            )
        is PlanChange.Added -> {
            val sets = change.exercise.sets
            pluralStringResource(
                R.plurals.plan_update_added,
                sets,
                name(change.exercise.exerciseId),
                sets,
            )
        }
        is PlanChange.Removed ->
            stringResource(R.string.plan_update_removed, name(change.exerciseId))
        is PlanChange.Order ->
            stringResource(
                R.string.plan_update_order,
                change.exerciseIds.joinToString(", ", transform = ::name),
            )
        is PlanChange.Supersets ->
            if (change.groups.isEmpty()) {
                stringResource(R.string.plan_update_supersets_split)
            } else {
                stringResource(
                    R.string.plan_update_supersets,
                    change.groups.joinToString(", ") { group ->
                        group.joinToString(" + ", transform = ::name)
                    },
                )
            }
    }
}
