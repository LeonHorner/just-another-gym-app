package at.leonhorner.justanothergymapp.ui.plans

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
import androidx.compose.material.icons.filled.Sync
import androidx.compose.material.icons.outlined.CheckCircle
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.core.model.PlanCycle
import at.leonhorner.justanothergymapp.core.model.PlanCycleStatus
import at.leonhorner.justanothergymapp.core.model.PlanDayState
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.supersetLabels
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.GymStoreState
import at.leonhorner.justanothergymapp.ui.components.CycleProgress
import at.leonhorner.justanothergymapp.ui.components.GymChevron
import at.leonhorner.justanothergymapp.ui.components.GymConfirmDialog
import at.leonhorner.justanothergymapp.ui.components.GymEmptyStateCard
import at.leonhorner.justanothergymapp.ui.components.GymFullScreenSheet
import at.leonhorner.justanothergymapp.ui.components.GymIconBadge
import at.leonhorner.justanothergymapp.ui.components.GymListRow
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymSectionDivider
import at.leonhorner.justanothergymapp.ui.components.GymTagPill
import at.leonhorner.justanothergymapp.ui.components.PlanDayStateLabel
import at.leonhorner.justanothergymapp.ui.exercises.ExerciseDetailSheet
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.UUID

/** Which page, sheet or dialog of the plans tab is open. Shared by the top bar and the content. */
class PlansScreenState {
    var isListOpen by mutableStateOf(false)
    var openedPlanId by mutableStateOf<UUID?>(null)
    var isCreating by mutableStateOf(false)
    var editingPlan by mutableStateOf<Plan?>(null)
    var historyPlan by mutableStateOf<Plan?>(null)
    var aiPlan by mutableStateOf<Plan?>(null)
    var planToDelete by mutableStateOf<Plan?>(null)
}

/** Top bar of the plans tab: the way to all plans, and creating one. */
@Composable
fun PlansTopBarActions(store: GymStore, screenState: PlansScreenState) {
    val state by store.state.collectAsState()
    if (state.activePlan == null) return
    TextButton(onClick = { screenState.isListOpen = true }) {
        Text(stringResource(R.string.plans_all), fontWeight = FontWeight.SemiBold)
    }
    NewPlanButton(screenState)
}

@Composable
private fun NewPlanButton(screenState: PlansScreenState) {
    IconButton(onClick = { screenState.isCreating = true }) {
        Icon(Icons.Filled.Add, contentDescription = stringResource(R.string.plans_new))
    }
}

/**
 * Menu on the page of [plan]: edit or delete it. Everything else to do with the plan is in its
 * card.
 */
@Composable
private fun PlanMenu(plan: Plan, screenState: PlansScreenState) {
    var isOpen by remember { mutableStateOf(false) }

    Box {
        IconButton(onClick = { isOpen = true }) {
            Icon(
                Icons.Filled.MoreVert,
                contentDescription = stringResource(R.string.plans_more_actions),
            )
        }
        DropdownMenu(expanded = isOpen, onDismissRequest = { isOpen = false }) {
            DropdownMenuItem(
                text = { Text(stringResource(R.string.plans_edit_title)) },
                leadingIcon = { Icon(Icons.Filled.Edit, contentDescription = null) },
                onClick = {
                    isOpen = false
                    screenState.editingPlan = plan
                },
            )
            DropdownMenuItem(
                text = {
                    Text(
                        stringResource(R.string.plans_delete),
                        color = MaterialTheme.colorScheme.error,
                    )
                },
                leadingIcon = {
                    Icon(
                        Icons.Filled.Delete,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.error,
                    )
                },
                onClick = {
                    isOpen = false
                    screenState.planToDelete = plan
                },
            )
        }
    }
}

/** Arrows in the card of the active plan: choose which of [plans] is active. */
@Composable
private fun SwitchPlanMenu(plans: List<Plan>, activePlan: Plan, onActivate: (UUID) -> Unit) {
    var isOpen by remember { mutableStateOf(false) }

    Box {
        IconButton(onClick = { isOpen = true }) {
            Icon(
                Icons.Filled.Sync,
                contentDescription = stringResource(R.string.plans_switch_active),
                tint = MaterialTheme.colorScheme.primary,
            )
        }
        DropdownMenu(expanded = isOpen, onDismissRequest = { isOpen = false }) {
            plans.forEach { plan ->
                val isActive = plan.id == activePlan.id
                DropdownMenuItem(
                    text = { Text(plan.name) },
                    trailingIcon = {
                        if (isActive) {
                            Icon(
                                Icons.Filled.Check,
                                contentDescription = null,
                                tint = MaterialTheme.colorScheme.primary,
                            )
                        }
                    },
                    onClick = {
                        isOpen = false
                        onActivate(plan.id)
                    },
                    modifier = Modifier.semantics { selected = isActive },
                )
            }
        }
    }
}

/** The active plan, structured like the iOS plans tab. All other plans are in their own list. */
@Composable
fun PlansScreen(store: GymStore, screenState: PlansScreenState) {
    val state by store.state.collectAsState()
    var openedExerciseId by remember { mutableStateOf<UUID?>(null) }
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
        PlanContent(
            store,
            activePlan,
            screenState,
            onOpenExercise = { openedExerciseId = it },
            isInPlansTab = true,
        )
    }

    if (screenState.isListOpen) {
        AllPlansPage(state, screenState)
    }

    state.snapshot.plans
        .firstOrNull { it.id == screenState.openedPlanId }
        ?.let { plan ->
            GymFullScreenSheet(
                title = plan.name,
                onDismiss = { screenState.openedPlanId = null },
                actions = { PlanMenu(plan, screenState) },
            ) { innerPadding ->
                PlanContent(
                    store = store,
                    plan = plan,
                    screenState = screenState,
                    onOpenExercise = { openedExerciseId = it },
                    modifier = Modifier.padding(innerPadding),
                )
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

    state.snapshot.exercises
        .firstOrNull { it.id == openedExerciseId }
        ?.let { exercise ->
            ExerciseDetailSheet(
                store = store,
                exercise = exercise,
                onDismiss = { openedExerciseId = null },
            )
        }

    screenState.planToDelete?.let { plan ->
        GymConfirmDialog(
            title = stringResource(R.string.plans_delete_title, plan.name),
            message = stringResource(R.string.plans_delete_message),
            confirmLabel = stringResource(R.string.common_delete),
            cancelLabel = stringResource(R.string.common_cancel),
            onConfirm = {
                store.deletePlan(plan.id)
                if (store.state.value.snapshot.plans.isEmpty()) screenState.isListOpen = false
                screenState.planToDelete = null
            },
            onDismiss = { screenState.planToDelete = null },
        )
    }
}

/** Every plan with its days. The active one comes first and is marked. */
@Composable
private fun AllPlansPage(state: GymStoreState, screenState: PlansScreenState) {
    GymFullScreenSheet(
        title = stringResource(R.string.plans_all),
        onDismiss = { screenState.isListOpen = false },
        actions = { NewPlanButton(screenState) },
    ) { innerPadding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize().padding(innerPadding),
            contentPadding = PaddingValues(16.dp),
        ) {
            item {
                GymSectionCard(contentPadding = PaddingValues(0.dp)) {
                    val plans =
                        state.snapshot.plans.sortedByDescending { it.id == state.activePlanId }
                    plans.forEachIndexed { index, plan ->
                        if (index > 0) GymSectionDivider(inset = 16.dp, verticalPadding = 0.dp)
                        GymListRow(
                            title = plan.name,
                            subtitle = plan.latestVersion?.days?.joinToString(" · ") { it.name },
                            onClick = { screenState.openedPlanId = plan.id },
                            trailing = {
                                if (plan.id == state.activePlanId)
                                    GymTagPill(text = stringResource(R.string.plans_active))
                                GymChevron()
                            },
                        )
                    }
                }
            }
        }
    }
}

/**
 * Card and days of a plan, the same for the active plan and for every other one. Only the card in
 * the plans tab has buttons to switch and edit the plan; the page of a plan has a menu instead.
 */
@Composable
private fun PlanContent(
    store: GymStore,
    plan: Plan,
    screenState: PlansScreenState,
    onOpenExercise: (UUID) -> Unit,
    modifier: Modifier = Modifier,
    isInPlansTab: Boolean = false,
) {
    val state by store.state.collectAsState()
    val exerciseNames =
        remember(state.snapshot.exercises) {
            state.snapshot.exercises.associate { it.id to it.name }
        }
    val cycle =
        remember(plan, state.snapshot.sessions) { PlanCycle.status(plan, state.snapshot.sessions) }
    val isActive = plan.id == state.activePlanId
    LazyColumn(
        modifier = modifier.fillMaxSize(),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 24.dp),
        verticalArrangement = Arrangement.spacedBy(20.dp),
    ) {
        item(key = "plan") {
            PlanCard(
                plan = plan,
                cycle = cycle,
                isActive = isActive,
                switchablePlans =
                    state.snapshot.plans.takeIf { isInPlansTab && it.size > 1 }.orEmpty(),
                onEdit = if (isInPlansTab) ({ screenState.editingPlan = plan }) else null,
                onActivate = { store.setActivePlan(it) },
                onHistory = { screenState.historyPlan = plan },
                onAiExchange = { screenState.aiPlan = plan },
            )
        }
        items(plan.latestVersion?.days.orEmpty(), key = { it.id }) { day ->
            PlanDaySection(day, cycle, isActive, exerciseNames, onOpenExercise)
        }
    }
}

/** Name, version and cycle of the plan with its actions. */
@Composable
private fun PlanCard(
    plan: Plan,
    cycle: PlanCycleStatus?,
    isActive: Boolean,
    switchablePlans: List<Plan>,
    onEdit: (() -> Unit)?,
    onActivate: (UUID) -> Unit,
    onHistory: () -> Unit,
    onAiExchange: () -> Unit,
) {
    val version = plan.latestVersion
    val dateFormatter = remember {
        DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withZone(ZoneId.systemDefault())
    }

    GymSectionCard(contentPadding = PaddingValues(0.dp)) {
        Column(
            modifier = Modifier.padding(start = 16.dp, top = 8.dp, end = 8.dp, bottom = 16.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    plan.name,
                    style = MaterialTheme.typography.titleMedium,
                    modifier =
                        Modifier.weight(1f)
                            .padding(vertical = if (onEdit == null) 8.dp else 0.dp)
                            .semantics { heading() },
                )
                if (switchablePlans.isNotEmpty()) SwitchPlanMenu(switchablePlans, plan, onActivate)
                if (onEdit != null) {
                    IconButton(onClick = onEdit) {
                        Icon(
                            Icons.Filled.Edit,
                            contentDescription = stringResource(R.string.plans_edit_title),
                            tint = MaterialTheme.colorScheme.primary,
                        )
                    }
                }
            }
            if (version != null) {
                Text(
                    text =
                        stringResource(
                            R.string.plans_version_info,
                            plan.versions.size,
                            dateFormatter.format(version.createdAt),
                        ),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            if (isActive) ActivePlanLabel()
            cycle?.let { CycleProgress(it) }
            version
                ?.reason
                ?.takeIf { it.isNotBlank() }
                ?.let {
                    Text(
                        it,
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
        }
        if (!isActive) {
            PlanAction(
                Icons.Outlined.CheckCircle,
                stringResource(R.string.plans_use_as_active),
                { onActivate(plan.id) },
                opensScreen = false,
            )
        }
        PlanAction(
            Icons.Filled.History,
            stringResource(R.string.plans_history_count, plan.versions.size),
            onHistory,
        )
        PlanAction(Icons.Filled.AutoAwesome, stringResource(R.string.plans_ai_adapt), onAiExchange)
    }
}

@Composable
private fun ActivePlanLabel() {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Icon(
            Icons.Filled.CheckCircle,
            contentDescription = null,
            tint = MaterialTheme.colorScheme.primary,
            modifier = Modifier.size(16.dp),
        )
        Spacer(Modifier.width(8.dp))
        Text(
            stringResource(R.string.plans_active_plan),
            style = MaterialTheme.typography.bodyMedium,
        )
    }
}

@Composable
private fun PlanAction(
    icon: ImageVector,
    label: String,
    onClick: () -> Unit,
    opensScreen: Boolean = true,
) {
    GymSectionDivider(inset = 60.dp, verticalPadding = 0.dp)
    GymListRow(
        title = label,
        onClick = onClick,
        leading = { GymIconBadge(icon, size = 32.dp) },
        trailing = { if (opensScreen) GymChevron() },
    )
}

/** A training day as its own card, with its name and state in the current cycle above it. */
@Composable
private fun PlanDaySection(
    day: TrainingDay,
    cycle: PlanCycleStatus?,
    isActive: Boolean,
    exerciseNames: Map<UUID, String>,
    onOpenExercise: (UUID) -> Unit,
) {
    Column {
        Row(
            modifier =
                Modifier.fillMaxWidth()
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
            // Only the active plan has a day that is trained next.
            cycle
                ?.dayState(day.id)
                ?.takeIf { isActive || it != PlanDayState.NEXT }
                ?.let { PlanDayStateLabel(it) }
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
                    subtitle =
                        listOfNotNull(
                                "${exercise.sets} × ${AppFormatting.formatRepRange(exercise.repRange)}",
                                exercise.restSeconds?.let { "$it s" },
                                exercise.warmUpSets
                                    .takeIf { it > 0 }
                                    ?.let {
                                        pluralStringResource(
                                            R.plurals.plans_warmup_sets_count,
                                            it,
                                            it,
                                        )
                                    },
                            )
                            .joinToString(" · "),
                    onClick = if (name != null) ({ onOpenExercise(exercise.exerciseId) }) else null,
                    trailing = {
                        if (labels[index].last().isLetter()) {
                            Icon(
                                Icons.Filled.Link,
                                contentDescription =
                                    stringResource(R.string.workout_superset_title),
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
