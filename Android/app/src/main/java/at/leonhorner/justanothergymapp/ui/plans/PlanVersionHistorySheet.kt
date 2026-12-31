package at.leonhorner.justanothergymapp.ui.plans

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AddCircleOutline
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Link
import androidx.compose.material.icons.filled.RemoveCircleOutline
import androidx.compose.material.icons.filled.SwapHoriz
import androidx.compose.material.icons.filled.SwapVert
import androidx.compose.material.icons.outlined.Flag
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateSetOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.core.model.PlanDayDiff
import at.leonhorner.justanothergymapp.core.model.PlanExerciseDiff
import at.leonhorner.justanothergymapp.core.model.PlanFieldChange
import at.leonhorner.justanothergymapp.core.model.PlanHistoryEntry
import at.leonhorner.justanothergymapp.core.model.PlanMove
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.history
import at.leonhorner.justanothergymapp.core.model.supersetLabels
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.ui.components.GymExpandableRow
import at.leonhorner.justanothergymapp.ui.components.GymFullScreenSheet
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymSectionDivider
import at.leonhorner.justanothergymapp.ui.components.GymTagPill
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.UUID

/** All versions of a plan, the newest first, each with its changes to the version before it. */
@Composable
fun PlanVersionHistorySheet(
    plan: Plan,
    exercises: List<Exercise>,
    onDismiss: () -> Unit,
) {
    val exerciseById = exercises.associateBy { it.id }
    val nameOf = { id: UUID -> exerciseById[id]?.name ?: "—" }
    val dateFormatter =
        DateTimeFormatter.ofLocalizedDateTime(FormatStyle.MEDIUM, FormatStyle.SHORT)
            .withZone(ZoneId.systemDefault())
    val openVersions = remember { mutableStateSetOf<UUID>() }

    GymFullScreenSheet(
        title = "${plan.name} · ${stringResource(R.string.plans_history)}",
        onDismiss = onDismiss,
    ) { innerPadding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize().padding(innerPadding),
            contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            items(plan.history, key = { it.version.id }) { entry ->
                val version = entry.version
                GymSectionCard(contentPadding = PaddingValues(0.dp)) {
                    Column(
                        modifier = Modifier.padding(16.dp),
                        verticalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        VersionHeader(
                            entry,
                            date = dateFormatter.format(version.createdAt),
                            isLatest = entry.number == plan.versions.size,
                        )
                        VersionChanges(entry.changes, exercises, nameOf)
                    }
                    GymSectionDivider(inset = 16.dp, verticalPadding = 0.dp)
                    val isOpen = version.id in openVersions
                    GymExpandableRow(
                        title = stringResource(R.string.plans_show_whole),
                        summary = version.days.joinToString(" · ") { it.name },
                        isExpanded = isOpen,
                        onToggle = {
                            if (isOpen) openVersions -= version.id else openVersions += version.id
                        },
                        titleStyle = MaterialTheme.typography.titleSmall,
                    )
                    if (isOpen) WholePlan(version, exercises, nameOf)
                }
            }
        }
    }
}

@Composable
private fun VersionHeader(entry: PlanHistoryEntry, date: String, isLatest: Boolean) {
    Column {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Text(
                text = stringResource(R.string.plans_version_number, entry.number),
                style = MaterialTheme.typography.titleMedium,
                modifier = Modifier.semantics { heading() },
            )
            if (isLatest) GymTagPill(text = stringResource(R.string.plans_latest_badge))
        }
        listOfNotNull(date, entry.version.reason?.takeIf { it.isNotBlank() }).forEach {
            Text(
                text = it,
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

/** [changes] is null for the initial version. */
@Composable
private fun VersionChanges(
    changes: List<PlanDayDiff>?,
    exercises: List<Exercise>,
    nameOf: (UUID) -> String,
) {
    if (changes == null) {
        ChangeRow(Icons.Outlined.Flag, stringResource(R.string.plans_reason_initial_version))
        return
    }
    if (changes.isEmpty()) {
        Text(
            stringResource(R.string.plans_no_changes),
            style = MaterialTheme.typography.bodyMedium,
        )
    }
    changes.forEach { day ->
        when (day) {
            is PlanDayDiff.Added ->
                AddedRow(R.string.plans_change_new_day, day.day.name, daySummary(day.day))
            is PlanDayDiff.Removed -> RemovedRow(day.day.name, daySummary(day.day))
            is PlanDayDiff.Changed -> DayChanges(day, exercises, nameOf)
        }
    }
}

@Composable
private fun DayChanges(
    day: PlanDayDiff.Changed,
    exercises: List<Exercise>,
    nameOf: (UUID) -> String,
) {
    val primary = MaterialTheme.colorScheme.primary
    Text(
        day.name,
        style = MaterialTheme.typography.titleSmall,
        modifier = Modifier.semantics { heading() },
    )
    day.oldName?.let {
        ChangeRow(
            Icons.Filled.Edit,
            stringResource(R.string.plans_change_renamed),
            "$it → ${day.name}",
            color = primary,
        )
    }
    day.move?.let {
        ChangeRow(
            Icons.Filled.SwapVert,
            stringResource(R.string.plans_change_moved),
            day.name,
            listOf(moveText(it)),
        )
    }
    day.exercises.forEach { change ->
        when (change) {
            is PlanExerciseDiff.Added ->
                AddedRow(
                    R.string.plans_change_new,
                    nameOf(change.exercise.exerciseId),
                    planExerciseSummary(change.exercise, exercises),
                )
            is PlanExerciseDiff.Removed ->
                RemovedRow(
                    nameOf(change.exercise.exerciseId),
                    planExerciseSummary(change.exercise, exercises),
                )
            is PlanExerciseDiff.Changed -> {
                val name = nameOf(change.exerciseId)
                val details =
                    change.fields.map { fieldText(it) } +
                        listOfNotNull(change.move?.let { moveText(it) })
                val replaced = change.replacedExerciseId
                when {
                    replaced != null ->
                        ChangeRow(
                            Icons.Filled.SwapHoriz,
                            stringResource(R.string.plans_change_replaced),
                            "${nameOf(replaced)} → $name",
                            details,
                            primary,
                        )
                    change.fields.isEmpty() ->
                        ChangeRow(
                            Icons.Filled.SwapVert,
                            stringResource(R.string.plans_change_moved),
                            name,
                            details,
                        )
                    else ->
                        ChangeRow(
                            Icons.Filled.Edit,
                            stringResource(R.string.plans_change_changed),
                            name,
                            details,
                            primary,
                        )
                }
            }
        }
    }
    day.supersets?.let { groups ->
        ChangeRow(
            Icons.Filled.Link,
            stringResource(R.string.plans_change_supersets),
            if (groups.isEmpty()) stringResource(R.string.plan_update_supersets_split)
            else
                groups.joinToString("\n") { group ->
                    group.joinToString(" + ", transform = nameOf)
                },
        )
    }
}

@Composable
private fun AddedRow(label: Int, name: String, summary: String) =
    ChangeRow(
        Icons.Filled.AddCircleOutline,
        stringResource(label),
        name,
        listOf(summary),
        MaterialTheme.colorScheme.tertiary,
    )

@Composable
private fun RemovedRow(name: String, summary: String) =
    ChangeRow(
        Icons.Filled.RemoveCircleOutline,
        stringResource(R.string.plans_change_removed),
        name,
        listOf(summary),
        MaterialTheme.colorScheme.error,
    )

/** Icon and word for the kind of change, never color alone. */
@Composable
private fun ChangeRow(
    icon: ImageVector,
    label: String,
    title: String? = null,
    details: List<String> = emptyList(),
    color: Color = MaterialTheme.colorScheme.onSurfaceVariant,
) {
    // TalkBack would read the arrow as "right arrow".
    val arrow = stringResource(R.string.plans_change_arrow)
    val description = (listOfNotNull(label, title) + details).joinToString(", ").replace("→", arrow)
    Row(
        modifier =
            Modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = description },
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalAlignment = Alignment.Top,
    ) {
        Icon(icon, contentDescription = null, tint = color, modifier = Modifier.size(20.dp))
        Column {
            Text(label, style = MaterialTheme.typography.labelMedium, color = color)
            title?.let { Text(it, style = MaterialTheme.typography.bodyMedium) }
            details.forEach {
                Text(
                    it,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
    }
}

@Composable
private fun moveText(move: PlanMove) =
    stringResource(R.string.plans_change_position, move.old, move.new)

@Composable
private fun fieldText(change: PlanFieldChange): String {
    val none = stringResource(R.string.plans_change_none)
    val inherited = stringResource(R.string.plans_change_rest_default)
    return when (change) {
        is PlanFieldChange.WorkingSets ->
            stringResource(R.string.plans_change_sets, change.old, change.new)
        is PlanFieldChange.WarmUpSets ->
            stringResource(R.string.plans_change_warmup_sets, change.old, change.new)
        is PlanFieldChange.Reps ->
            stringResource(
                R.string.plans_change_reps,
                AppFormatting.formatRepRange(change.old),
                AppFormatting.formatRepRange(change.new),
            )
        is PlanFieldChange.Rest ->
            stringResource(
                R.string.plans_change_rest,
                change.old?.let { "$it s" } ?: inherited,
                change.new?.let { "$it s" } ?: inherited,
            )
        is PlanFieldChange.Note ->
            stringResource(R.string.plans_change_note, change.old ?: none, change.new ?: none)
    }
}

@Composable
private fun WholePlan(version: PlanVersion, exercises: List<Exercise>, nameOf: (UUID) -> String) {
    Column(
        modifier = Modifier.padding(start = 16.dp, end = 16.dp, bottom = 16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        version.days.forEach { day ->
            Column {
                Text(day.name, style = MaterialTheme.typography.labelLarge)
                val labels = day.exercises.supersetLabels()
                val lines =
                    day.exercises.mapIndexed { index, exercise ->
                        "${labels[index]}. ${nameOf(exercise.exerciseId)} · ${planExerciseSummary(exercise, exercises)}"
                    }
                lines
                    .ifEmpty { listOf(stringResource(R.string.plans_day_empty)) }
                    .forEach {
                        Text(
                            it,
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
            }
        }
    }
}
