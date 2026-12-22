package at.leonhorner.justanothergymapp.ui.plans

import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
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
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.ExpandLess
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.filled.History
import androidx.compose.material.icons.filled.Link
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.SkipNext
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.core.model.PlanCycle
import at.leonhorner.justanothergymapp.core.model.PlanCycleStatus
import at.leonhorner.justanothergymapp.core.model.TrainingDay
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
import at.leonhorner.justanothergymapp.ui.components.GymTagPill
import at.leonhorner.justanothergymapp.ui.exercises.ExerciseDetailSheet
import java.util.UUID

@Composable
fun PlansScreen(
    store: GymStore,
    openCreatePlanTrigger: Boolean = false,
    onConsumeCreatePlanTrigger: () -> Unit = {},
) {
    val state by store.state.collectAsState()
    var showCreateEditor by remember { mutableStateOf(false) }
    var editingPlan by remember { mutableStateOf<Plan?>(null) }
    var historyPlan by remember { mutableStateOf<Plan?>(null) }
    var aiPlan by remember { mutableStateOf<Plan?>(null) }
    var planToDelete by remember { mutableStateOf<Plan?>(null) }
    var openedExerciseId by remember { mutableStateOf<UUID?>(null) }
    val exerciseNames = remember(state.snapshot.exercises) { state.snapshot.exercises.associate { it.id to it.name } }

    LaunchedEffect(openCreatePlanTrigger) {
        if (openCreatePlanTrigger) {
            showCreateEditor = true
            onConsumeCreatePlanTrigger()
        }
    }

    Scaffold(
        // The app shell already leaves room for the system bars.
        contentWindowInsets = WindowInsets(0),
        containerColor = MaterialTheme.colorScheme.background,
        floatingActionButton = {
            FloatingActionButton(
                onClick = { showCreateEditor = true },
                containerColor = MaterialTheme.colorScheme.primary,
                contentColor = MaterialTheme.colorScheme.onPrimary,
            ) {
                Icon(Icons.Filled.Add, contentDescription = stringResource(R.string.plans_new))
            }
        },
    ) { innerPadding ->
        if (state.snapshot.plans.isEmpty()) {
            GymEmptyStateCard(
                icon = Icons.AutoMirrored.Filled.ListAlt,
                title = stringResource(R.string.plans_empty_title),
                subtitle = stringResource(R.string.plans_empty_subtitle),
                actionLabel = stringResource(R.string.plans_new),
                onAction = { showCreateEditor = true },
                modifier = Modifier
                    .fillMaxSize()
                    .padding(innerPadding),
            )
        } else {
            LazyColumn(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(innerPadding),
                contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 96.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                items(state.snapshot.plans, key = { it.id }) { plan ->
                    val isActive = state.activePlan?.id == plan.id
                    val cycle = remember(plan, state.snapshot.sessions) { PlanCycle.status(plan, state.snapshot.sessions) }
                    PlanCard(
                        plan = plan,
                        isActive = isActive,
                        cycle = cycle,
                        exerciseNames = exerciseNames,
                        onSetActive = { store.setActivePlan(plan.id) },
                        onEdit = { editingPlan = plan },
                        onHistory = { historyPlan = plan },
                        onAiReview = { aiPlan = plan },
                        onDelete = { planToDelete = plan },
                        onOpenExercise = { openedExerciseId = it },
                    )
                }
            }
        }
    }

    if (showCreateEditor) {
        PlanEditorSheet(
            store = store,
            existingPlan = null,
            onDismiss = { showCreateEditor = false },
        )
    }

    editingPlan?.let { plan ->
        PlanEditorSheet(
            store = store,
            existingPlan = plan,
            onDismiss = { editingPlan = null },
        )
    }

    historyPlan?.let { plan ->
        PlanVersionHistorySheet(
            plan = plan,
            exercises = state.snapshot.exercises,
            onDismiss = { historyPlan = null },
        )
    }

    aiPlan?.let { plan ->
        AIExchangeSheet(
            store = store,
            plan = plan,
            onDismiss = { aiPlan = null },
        )
    }

    state.snapshot.exercises.firstOrNull { it.id == openedExerciseId }?.let { exercise ->
        ExerciseDetailSheet(store = store, exercise = exercise, onDismiss = { openedExerciseId = null })
    }

    planToDelete?.let { plan ->
        GymConfirmDialog(
            title = stringResource(R.string.plans_delete_title, plan.name),
            message = stringResource(R.string.plans_delete_message),
            confirmLabel = stringResource(R.string.common_delete),
            cancelLabel = stringResource(R.string.common_cancel),
            onConfirm = {
                store.deletePlan(plan.id)
                planToDelete = null
            },
            onDismiss = { planToDelete = null },
        )
    }
}

/** A plan with its actions and days. Only the active plan starts expanded to keep the list short. */
@Composable
private fun PlanCard(
    plan: Plan,
    isActive: Boolean,
    cycle: PlanCycleStatus?,
    exerciseNames: Map<UUID, String>,
    onSetActive: () -> Unit,
    onEdit: () -> Unit,
    onHistory: () -> Unit,
    onAiReview: () -> Unit,
    onDelete: () -> Unit,
    onOpenExercise: (UUID) -> Unit,
) {
    val days = plan.latestVersion?.days.orEmpty()
    var isExpanded by rememberSaveable { mutableStateOf(isActive) }

    GymSectionCard(contentPadding = PaddingValues(bottom = 8.dp)) {
        Column(modifier = Modifier.padding(start = 16.dp, top = 8.dp, end = 4.dp, bottom = 12.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = plan.name,
                    style = MaterialTheme.typography.titleLarge,
                    modifier = Modifier.weight(1f).semantics { heading() },
                )
                if (isActive) GymTagPill(text = stringResource(R.string.plans_active_badge))
                PlanMenu(onDelete = onDelete)
            }
            Text(
                text = stringResource(R.string.plans_summary, days.size, days.sumOf { it.exercises.size }, plan.versions.size),
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            cycle?.let { CycleProgress(it, Modifier.padding(top = 4.dp)) }
        }

        if (!isActive) PlanAction(Icons.Filled.CheckCircle, R.string.plans_set_active, onSetActive)
        PlanAction(Icons.Filled.Edit, R.string.common_edit, onEdit)
        PlanAction(Icons.Filled.History, R.string.plans_history, onHistory)
        PlanAction(Icons.Filled.AutoAwesome, R.string.plans_ai_review, onAiReview)

        if (days.isNotEmpty()) {
            GymSectionDivider(verticalPadding = 0.dp)
            TextButton(
                onClick = { isExpanded = !isExpanded },
                modifier = Modifier.fillMaxWidth().padding(horizontal = 8.dp).heightIn(min = 48.dp),
            ) {
                Text(stringResource(if (isExpanded) R.string.plans_hide_days else R.string.plans_show_days))
                Spacer(Modifier.width(4.dp))
                Icon(if (isExpanded) Icons.Filled.ExpandLess else Icons.Filled.ExpandMore, contentDescription = null)
            }
            if (isExpanded) PlanDays(days, cycle, exerciseNames, onOpenExercise)
        }
    }
}

@Composable
private fun PlanAction(icon: ImageVector, @StringRes label: Int, onClick: () -> Unit) {
    GymSectionDivider(inset = 60.dp, verticalPadding = 0.dp)
    GymListRow(
        title = stringResource(label),
        onClick = onClick,
        leading = { GymIconBadge(icon, size = 32.dp) },
    )
}

@Composable
private fun PlanDays(
    days: List<TrainingDay>,
    cycle: PlanCycleStatus?,
    exerciseNames: Map<UUID, String>,
    onOpenExercise: (UUID) -> Unit,
) {
    days.forEach { day ->
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .background(MaterialTheme.colorScheme.background)
                .padding(horizontal = 16.dp, vertical = 10.dp)
                .semantics(mergeDescendants = true) { heading() },
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(day.name, style = MaterialTheme.typography.titleSmall, modifier = Modifier.weight(1f))
            when {
                cycle == null -> Unit
                day.id in cycle.trainedDayIds -> DayState(Icons.Filled.CheckCircle, R.string.plans_day_done)
                day.id in cycle.skippedDayIds -> DayState(Icons.Filled.SkipNext, R.string.workout_skipped)
                day.id == cycle.nextDay.id -> DayState(Icons.AutoMirrored.Filled.ArrowForward, R.string.plans_day_next)
            }
        }
        if (day.exercises.isEmpty()) {
            Text(
                text = stringResource(R.string.plans_day_empty),
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(16.dp),
            )
        }
        day.exercises.forEachIndexed { index, exercise ->
            val name = exerciseNames[exercise.exerciseId]
            if (index > 0) GymSectionDivider(inset = 16.dp, verticalPadding = 0.dp)
            GymListRow(
                title = name ?: "—",
                subtitle = listOfNotNull(
                    "${exercise.sets} × ${AppFormatting.formatRepRange(exercise.repRange)}",
                    exercise.restSeconds?.let { "$it s" },
                ).joinToString(" · "),
                onClick = if (name != null) ({ onOpenExercise(exercise.exerciseId) }) else null,
                trailing = {
                    if (exercise.supersetGroup != null) {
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

/** State of a day in the current cycle. */
@Composable
private fun DayState(icon: ImageVector, @StringRes label: Int) {
    Icon(icon, contentDescription = null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(16.dp))
    Spacer(Modifier.width(4.dp))
    Text(stringResource(label), style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
}

@Composable
private fun PlanMenu(onDelete: () -> Unit) {
    var isOpen by remember { mutableStateOf(false) }
    Box {
        IconButton(onClick = { isOpen = true }) {
            Icon(Icons.Filled.MoreVert, contentDescription = stringResource(R.string.plans_more_actions))
        }
        DropdownMenu(expanded = isOpen, onDismissRequest = { isOpen = false }) {
            DropdownMenuItem(
                text = { Text(stringResource(R.string.plans_delete), color = MaterialTheme.colorScheme.error) },
                leadingIcon = { Icon(Icons.Filled.Delete, contentDescription = null, tint = MaterialTheme.colorScheme.error) },
                onClick = {
                    isOpen = false
                    onDelete()
                },
            )
        }
    }
}
