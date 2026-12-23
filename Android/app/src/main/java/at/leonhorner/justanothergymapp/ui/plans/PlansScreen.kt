package at.leonhorner.justanothergymapp.ui.plans

import androidx.annotation.StringRes
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowForward
import androidx.compose.material.icons.automirrored.filled.ListAlt
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.History
import androidx.compose.material.icons.filled.Link
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.SkipNext
import androidx.compose.material.icons.filled.UnfoldMore
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.core.model.PlanCycle
import at.leonhorner.justanothergymapp.core.model.PlanCycleStatus
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.supersetLabels
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.ui.components.CycleProgress
import at.leonhorner.justanothergymapp.ui.components.GymChevron
import at.leonhorner.justanothergymapp.ui.components.GymConfirmDialog
import at.leonhorner.justanothergymapp.ui.components.GymEmptyStateCard
import at.leonhorner.justanothergymapp.ui.components.GymIconBadge
import at.leonhorner.justanothergymapp.ui.components.GymListRow
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymSectionDivider
import at.leonhorner.justanothergymapp.ui.exercises.ExerciseDetailSheet
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.UUID

/** Which sheet or dialog of the plans tab is open. Shared by the top bar menu and the content. */
class PlansScreenState {
    var isCreating by mutableStateOf(false)
    var editingPlan by mutableStateOf<Plan?>(null)
    var historyPlan by mutableStateOf<Plan?>(null)
    var aiPlan by mutableStateOf<Plan?>(null)
    var planToDelete by mutableStateOf<Plan?>(null)
}

/** Overflow menu for the top bar with the actions for the active plan. */
@Composable
fun PlansMenu(store: GymStore, screenState: PlansScreenState) {
    val state by store.state.collectAsState()
    val activePlan = state.activePlan
    var isOpen by remember { mutableStateOf(false) }

    @Composable
    fun Item(@StringRes label: Int, icon: ImageVector, color: Color = MaterialTheme.colorScheme.onSurface, onClick: () -> Unit) {
        DropdownMenuItem(
            text = { Text(stringResource(label), color = color) },
            leadingIcon = { Icon(icon, contentDescription = null, tint = color) },
            onClick = {
                isOpen = false
                onClick()
            },
        )
    }

    Box {
        IconButton(onClick = { isOpen = true }) {
            Icon(Icons.Filled.MoreVert, contentDescription = stringResource(R.string.plans_more_actions))
        }
        DropdownMenu(expanded = isOpen, onDismissRequest = { isOpen = false }) {
            Item(R.string.plans_new, Icons.Filled.Add) { screenState.isCreating = true }
            if (activePlan != null) {
                Item(R.string.plans_edit_active, Icons.Filled.Edit) { screenState.editingPlan = activePlan }
                Item(R.string.plans_ai_review, Icons.Filled.AutoAwesome) { screenState.aiPlan = activePlan }
                HorizontalDivider()
                Item(R.string.plans_delete, Icons.Filled.Delete, MaterialTheme.colorScheme.error) {
                    screenState.planToDelete = activePlan
                }
            }
        }
    }
}

/** The active plan with its actions and days, structured like the iOS plans tab. */
@Composable
fun PlansScreen(store: GymStore, screenState: PlansScreenState) {
    val state by store.state.collectAsState()
    var openedExerciseId by remember { mutableStateOf<UUID?>(null) }
    val exerciseNames = remember(state.snapshot.exercises) { state.snapshot.exercises.associate { it.id to it.name } }
    val plans = state.snapshot.plans
    val cycles = remember(plans, state.snapshot.sessions) {
        plans.associate { it.id to PlanCycle.status(it, state.snapshot.sessions) }
    }
    val activePlan = state.activePlan

    if (activePlan == null) {
        GymEmptyStateCard(
            icon = Icons.AutoMirrored.Filled.ListAlt,
            title = stringResource(R.string.plans_empty_title),
            subtitle = stringResource(R.string.plans_empty_subtitle),
            actionLabel = stringResource(R.string.plans_new),
            onAction = { screenState.isCreating = true },
            modifier = Modifier.fillMaxSize(),
        )
    } else {
        val cycle = cycles[activePlan.id]
        LazyColumn(
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(20.dp),
        ) {
            if (plans.size > 1) {
                item(key = "picker") {
                    ActivePlanPicker(plans, activePlan, cycles, onSelect = { store.setActivePlan(it.id) })
                }
            }
            item(key = "plan") {
                PlanCard(
                    plan = activePlan,
                    cycle = cycle,
                    onEdit = { screenState.editingPlan = activePlan },
                    onHistory = { screenState.historyPlan = activePlan },
                    onAiExchange = { screenState.aiPlan = activePlan },
                )
            }
            items(activePlan.latestVersion?.days.orEmpty(), key = { it.id }) { day ->
                PlanDaySection(day, cycle, exerciseNames, onOpenExercise = { openedExerciseId = it })
            }
        }
    }

    if (screenState.isCreating) {
        PlanEditorSheet(
            store = store,
            existingPlan = null,
            onDismiss = { screenState.isCreating = false },
        )
    }

    screenState.editingPlan?.let { plan ->
        PlanEditorSheet(
            store = store,
            existingPlan = plan,
            onDismiss = { screenState.editingPlan = null },
        )
    }

    screenState.historyPlan?.let { plan ->
        PlanVersionHistorySheet(
            plan = plan,
            exercises = state.snapshot.exercises,
            onDismiss = { screenState.historyPlan = null },
        )
    }

    screenState.aiPlan?.let { plan ->
        AIExchangeSheet(
            store = store,
            plan = plan,
            onDismiss = { screenState.aiPlan = null },
        )
    }

    state.snapshot.exercises.firstOrNull { it.id == openedExerciseId }?.let { exercise ->
        ExerciseDetailSheet(store = store, exercise = exercise, onDismiss = { openedExerciseId = null })
    }

    screenState.planToDelete?.let { plan ->
        GymConfirmDialog(
            title = stringResource(R.string.plans_delete_title, plan.name),
            message = stringResource(R.string.plans_delete_message),
            confirmLabel = stringResource(R.string.common_delete),
            cancelLabel = stringResource(R.string.common_cancel),
            onConfirm = {
                store.deletePlan(plan.id)
                screenState.planToDelete = null
            },
            onDismiss = { screenState.planToDelete = null },
        )
    }
}

/** Shows the active plan by name and switches to another one. */
@Composable
private fun ActivePlanPicker(
    plans: List<Plan>,
    activePlan: Plan,
    cycles: Map<UUID, PlanCycleStatus?>,
    onSelect: (Plan) -> Unit,
) {
    var isOpen by remember { mutableStateOf(false) }

    @Composable
    fun subtitle(plan: Plan) = cycles[plan.id]?.let { stringResource(R.string.plans_cycle_number, it.number) }

    GymSectionCard(header = stringResource(R.string.plans_active_plan), contentPadding = PaddingValues(0.dp)) {
        Box {
            GymListRow(
                title = activePlan.name,
                subtitle = subtitle(activePlan),
                onClick = { isOpen = true },
                trailing = {
                    Icon(
                        Icons.Filled.UnfoldMore,
                        contentDescription = stringResource(R.string.plans_switch),
                        tint = MaterialTheme.colorScheme.primary,
                    )
                },
            )
            DropdownMenu(expanded = isOpen, onDismissRequest = { isOpen = false }) {
                plans.forEach { plan ->
                    val isActive = plan.id == activePlan.id
                    DropdownMenuItem(
                        text = {
                            Column(modifier = Modifier.padding(vertical = 8.dp)) {
                                Text(plan.name)
                                subtitle(plan)?.let {
                                    Text(
                                        it,
                                        style = MaterialTheme.typography.bodySmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    )
                                }
                            }
                        },
                        trailingIcon = {
                            if (isActive) {
                                Icon(Icons.Filled.Check, contentDescription = null, tint = MaterialTheme.colorScheme.primary)
                            }
                        },
                        onClick = {
                            isOpen = false
                            onSelect(plan)
                        },
                        modifier = Modifier.semantics { selected = isActive },
                    )
                }
            }
        }
    }
}

/** Name, version and cycle of the plan with its actions. */
@Composable
private fun PlanCard(
    plan: Plan,
    cycle: PlanCycleStatus?,
    onEdit: () -> Unit,
    onHistory: () -> Unit,
    onAiExchange: () -> Unit,
) {
    val version = plan.latestVersion
    val dateFormatter = remember {
        DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withZone(ZoneId.systemDefault())
    }

    GymSectionCard(contentPadding = PaddingValues(0.dp)) {
        Column(
            modifier = Modifier.padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Text(plan.name, style = MaterialTheme.typography.titleMedium, modifier = Modifier.semantics { heading() })
            if (version != null) {
                Text(
                    text = stringResource(R.string.plans_version_info, plan.versions.size, dateFormatter.format(version.createdAt)),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            cycle?.let { CycleProgress(it) }
            version?.reason?.takeIf { it.isNotBlank() }?.let {
                Text(it, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
        PlanAction(Icons.Filled.Edit, stringResource(R.string.plans_edit_new_version), onEdit)
        PlanAction(Icons.Filled.History, stringResource(R.string.plans_history_count, plan.versions.size), onHistory)
        PlanAction(Icons.Filled.AutoAwesome, stringResource(R.string.plans_ai_export_import), onAiExchange)
    }
}

@Composable
private fun PlanAction(icon: ImageVector, label: String, onClick: () -> Unit) {
    GymSectionDivider(inset = 60.dp, verticalPadding = 0.dp)
    GymListRow(
        title = label,
        onClick = onClick,
        leading = { GymIconBadge(icon, size = 32.dp) },
    )
}

/** A training day as its own card, with its name and state in the current cycle above it. */
@Composable
private fun PlanDaySection(
    day: TrainingDay,
    cycle: PlanCycleStatus?,
    exerciseNames: Map<UUID, String>,
    onOpenExercise: (UUID) -> Unit,
) {
    Column {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = 16.dp, end = 16.dp, bottom = 8.dp)
                .semantics(mergeDescendants = true) { heading() },
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = day.name,
                style = MaterialTheme.typography.titleSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.weight(1f),
            )
            when {
                cycle == null -> Unit
                day.id in cycle.trainedDayIds -> DayState(Icons.Filled.CheckCircle, R.string.plans_day_done)
                day.id in cycle.skippedDayIds -> DayState(Icons.Filled.SkipNext, R.string.workout_skipped)
                day.id == cycle.nextDay.id -> DayState(Icons.AutoMirrored.Filled.ArrowForward, R.string.plans_day_next)
            }
        }
        GymSectionCard(contentPadding = PaddingValues(0.dp)) {
            if (day.exercises.isEmpty()) {
                Text(
                    text = stringResource(R.string.plans_day_empty),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(16.dp),
                )
            }
            val labels = day.exercises.supersetLabels()
            day.exercises.forEachIndexed { index, exercise ->
                val name = exerciseNames[exercise.exerciseId]
                if (index > 0) GymSectionDivider(inset = 16.dp, verticalPadding = 0.dp)
                GymListRow(
                    title = "${labels[index]}. ${name ?: "—"}",
                    subtitle = listOfNotNull(
                        "${exercise.sets} × ${AppFormatting.formatRepRange(exercise.repRange)}",
                        exercise.restSeconds?.let { "$it s" },
                    ).joinToString(" · "),
                    onClick = if (name != null) ({ onOpenExercise(exercise.exerciseId) }) else null,
                    trailing = {
                        if (labels[index].last().isLetter()) {
                            Icon(
                                Icons.Filled.Link,
                                contentDescription = stringResource(R.string.workout_superset_title),
                                tint = MaterialTheme.colorScheme.primary,
                                modifier = Modifier.size(18.dp),
                            )
                        }
                        if (name != null) GymChevron()
                    },
                )
            }
        }
    }
}

/** State of a day in the current cycle. */
@Composable
private fun DayState(icon: ImageVector, @StringRes label: Int) {
    Icon(icon, contentDescription = null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(16.dp))
    Spacer(Modifier.width(4.dp))
    Text(stringResource(label), style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
}
