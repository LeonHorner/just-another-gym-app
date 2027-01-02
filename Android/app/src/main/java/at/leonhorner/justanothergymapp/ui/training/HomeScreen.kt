package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowForward
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.FileDownload
import androidx.compose.material.icons.filled.FitnessCenter
import androidx.compose.material.icons.filled.LocationOn
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.SkipNext
import androidx.compose.material.icons.filled.UnfoldMore
import androidx.compose.material.icons.outlined.PlayCircle
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Gym
import at.leonhorner.justanothergymapp.core.model.PlanCycle
import at.leonhorner.justanothergymapp.core.model.PlanDayRestart
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.upcoming
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.training.TrainingCalendarModel
import at.leonhorner.justanothergymapp.ui.bodyweight.BodyWeightEditorSheet
import at.leonhorner.justanothergymapp.ui.bodyweight.BodyWeightRow
import at.leonhorner.justanothergymapp.ui.bodyweight.LocalTracksBodyWeight
import at.leonhorner.justanothergymapp.ui.components.BarFontScale
import at.leonhorner.justanothergymapp.ui.components.CycleProgress
import at.leonhorner.justanothergymapp.ui.components.GymChevron
import at.leonhorner.justanothergymapp.ui.components.GymConfirmDialog
import at.leonhorner.justanothergymapp.ui.components.GymIconBadge
import at.leonhorner.justanothergymapp.ui.components.GymListRow
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymSectionDivider
import at.leonhorner.justanothergymapp.ui.components.GymSectionTitle
import at.leonhorner.justanothergymapp.ui.components.GymSegmentedSelector
import at.leonhorner.justanothergymapp.ui.components.PlanDayStateLabel
import at.leonhorner.justanothergymapp.ui.planned.LocalStartPlannedWorkout
import at.leonhorner.justanothergymapp.ui.planned.PlannedWorkoutPages
import at.leonhorner.justanothergymapp.ui.planned.PlannedWorkoutPagesState
import at.leonhorner.justanothergymapp.ui.planned.PlannedWorkoutRow
import at.leonhorner.justanothergymapp.ui.theme.GymThemeTokens
import java.time.Instant
import java.time.ZoneId
import java.util.UUID

@Composable
fun HomeScreen(
    store: GymStore,
    /** Title of the workout in progress. While set, the primary button resumes it. */
    activeWorkoutTitle: String?,
    onResumeWorkout: () -> Unit,
    onOpenCreatePlan: () -> Unit,
    onOpenBackupImport: () -> Unit,
    onStartPlanDay: (PlanVersion, TrainingDay, UUID?) -> Unit,
    onStartFreeWorkout: (UUID?) -> Unit,
    onOpenPlannedWorkouts: () -> Unit = {},
) {
    val state by store.state.collectAsState()
    var showNewGymDialog by remember { mutableStateOf(false) }
    var newGymName by remember { mutableStateOf("") }
    var showHistorySheet by remember { mutableStateOf(false) }
    var showCalendarSheet by remember { mutableStateOf(false) }
    val tracksBodyWeight = LocalTracksBodyWeight.current
    var isLoggingWeight by remember { mutableStateOf(false) }
    var openedSession by remember { mutableStateOf<WorkoutSession?>(null) }
    val plannedPages = remember { PlannedWorkoutPagesState() }
    var dayToRestart by remember { mutableStateOf<TrainingDay?>(null) }

    val selectedGym =
        state.lastSelectedGymId?.let { id -> state.snapshot.gyms.firstOrNull { it.id == id } }
    val activePlan = state.activePlan
    val latestVersion = activePlan?.latestVersion
    val cycle =
        remember(activePlan, state.snapshot.sessions) {
            activePlan?.let { PlanCycle.status(it, state.snapshot.sessions) }
        }
    val nextDay = cycle?.nextDay
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 24.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        if (state.isEmptyFirstLaunch) {
            item {
                GymSectionCard {
                    GymIconBadge(Icons.Filled.FitnessCenter, size = 56.dp)
                    Spacer(Modifier.height(14.dp))
                    Text(
                        text = stringResource(R.string.home_welcome_title),
                        style =
                            MaterialTheme.typography.headlineSmall.copy(
                                fontWeight = FontWeight.Bold
                            ),
                    )
                    Spacer(Modifier.height(4.dp))
                    Text(
                        text = stringResource(R.string.home_welcome_subtitle),
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Spacer(Modifier.height(14.dp))
                    GymSegmentedSelector(
                        options = WeightUnit.entries,
                        selected = state.weightUnit,
                        labelFor = { it.rawValue },
                        onSelect = { store.setWeightUnit(it) },
                    )
                }
            }

            item {
                if (activeWorkoutTitle != null) {
                    ResumeWorkoutButton(activeWorkoutTitle, onResumeWorkout)
                } else {
                    HomeChoiceCard(
                        icon = Icons.Filled.PlayArrow,
                        title = stringResource(R.string.home_start_free),
                        subtitle = stringResource(R.string.home_start_free_sub),
                        onClick = { onStartFreeWorkout(selectedGym?.id) },
                    )
                }
            }
            item {
                HomeChoiceCard(
                    icon = Icons.Filled.Add,
                    title = stringResource(R.string.plans_new),
                    subtitle = stringResource(R.string.home_create_plan_sub),
                    onClick = onOpenCreatePlan,
                )
            }
            item {
                HomeChoiceCard(
                    icon = Icons.Filled.FileDownload,
                    title = stringResource(R.string.settings_import_backup),
                    subtitle = stringResource(R.string.home_import_backup_sub),
                    onClick = onOpenBackupImport,
                )
            }
        } else {
            item {
                WeekCard(
                    store.now(),
                    state.snapshot.sessions,
                    onClick = { showCalendarSheet = true },
                ) {
                    if (tracksBodyWeight) {
                        GymSectionDivider(verticalPadding = 12.dp)
                        BodyWeightRow(
                            entries = state.snapshot.bodyWeights,
                            unit = state.weightUnit,
                            now = store.now(),
                            onLogWeight = { isLoggingWeight = true },
                        )
                    }
                }
            }

            item {
                GymSectionCard(contentPadding = PaddingValues(20.dp)) {
                    val hasNextDay =
                        activePlan != null &&
                            latestVersion != null &&
                            cycle != null &&
                            nextDay != null
                    GymPicker(
                        selectedName = selectedGym?.name,
                        gyms = state.snapshot.activeGyms,
                        onSelect = { store.setLastSelectedGym(it) },
                        onAdd = { showNewGymDialog = true },
                    )
                    Spacer(Modifier.height(14.dp))
                    if (hasNextDay) {
                        Text(
                            text = activePlan!!.name,
                            style = MaterialTheme.typography.labelLarge,
                            color = MaterialTheme.colorScheme.primary,
                        )
                        Text(text = nextDay!!.name, style = MaterialTheme.typography.headlineMedium)
                        Spacer(Modifier.height(4.dp))
                        Text(
                            text =
                                pluralStringResource(
                                    R.plurals.exercise_count,
                                    nextDay.exercises.size,
                                    nextDay.exercises.size,
                                ),
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                        CycleProgress(cycle!!, Modifier.padding(top = 2.dp))
                    } else {
                        Text(
                            text = stringResource(R.string.session_free_title),
                            style = MaterialTheme.typography.headlineMedium,
                        )
                        Spacer(Modifier.height(4.dp))
                        Text(
                            text = stringResource(R.string.home_start_free_sub),
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                    Spacer(Modifier.height(18.dp))
                    when {
                        activeWorkoutTitle != null ->
                            ResumeWorkoutButton(activeWorkoutTitle, onResumeWorkout)
                        hasNextDay -> {
                            StartButton(stringResource(R.string.home_start_day, nextDay!!.name)) {
                                onStartPlanDay(latestVersion!!, nextDay, selectedGym?.id)
                            }
                            Spacer(Modifier.height(10.dp))
                            FilledTonalButton(
                                onClick = { onStartFreeWorkout(selectedGym?.id) },
                                modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp),
                            ) {
                                Icon(Icons.Filled.Add, contentDescription = null)
                                Spacer(Modifier.width(6.dp))
                                Text(stringResource(R.string.home_start_free))
                            }
                            TextButton(
                                onClick = { store.skipTrainingDay(nextDay.id, activePlan!!.id) },
                                modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp),
                            ) {
                                Icon(Icons.Filled.SkipNext, contentDescription = null)
                                Spacer(Modifier.width(6.dp))
                                Text(stringResource(R.string.home_skip_day, nextDay.name))
                            }
                        }
                        else -> {
                            StartButton(stringResource(R.string.home_start_free)) {
                                onStartFreeWorkout(selectedGym?.id)
                            }
                            TextButton(
                                onClick = onOpenCreatePlan,
                                modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp),
                            ) {
                                Text(stringResource(R.string.plans_new))
                            }
                        }
                    }
                    cycle?.undoableSkip?.let { skip ->
                        SkippedDayRow(
                            dayName =
                                latestVersion
                                    ?.days
                                    ?.firstOrNull { it.id == skip.trainingDayId }
                                    ?.name
                                    .orEmpty(),
                            onUndo = { store.undoSkippedDay(skip.id, activePlan!!.id) },
                        )
                    }
                }
            }

            // Only shown while something is planned.
            val today = store.now().atZone(ZoneId.systemDefault()).toLocalDate()
            val planned = state.snapshot.plannedWorkouts.upcoming(today)
            if (planned.isNotEmpty()) {
                item {
                    GymSectionTitle(stringResource(R.string.planned_title)) {
                        if (planned.size > PLANNED_WORKOUT_COUNT) {
                            TextButton(onClick = onOpenPlannedWorkouts) {
                                Text(stringResource(R.string.home_see_all))
                            }
                        }
                        IconButton(onClick = { plannedPages.plan(store.now()) }) {
                            Icon(
                                Icons.Filled.Add,
                                contentDescription = stringResource(R.string.planned_new),
                                tint = MaterialTheme.colorScheme.primary,
                            )
                        }
                    }
                }
                item {
                    GymSectionCard(contentPadding = PaddingValues(0.dp)) {
                        planned.take(PLANNED_WORKOUT_COUNT).forEachIndexed { index, workout ->
                            if (index > 0) GymSectionDivider(inset = 16.dp, verticalPadding = 0.dp)
                            PlannedWorkoutRow(
                                workout,
                                today,
                                onOpen = { plannedPages.openedId = workout.id },
                            )
                        }
                    }
                }
            }

            val otherDays = latestVersion?.days.orEmpty().filter { it.id != nextDay?.id }
            if (activeWorkoutTitle == null && latestVersion != null && otherDays.isNotEmpty()) {
                item { GymSectionTitle(stringResource(R.string.home_other_days)) }
                item {
                    GymSectionCard(contentPadding = PaddingValues(0.dp)) {
                        otherDays.forEachIndexed { index, day ->
                            if (index > 0) GymSectionDivider(inset = 16.dp, verticalPadding = 0.dp)
                            val startLabel = stringResource(R.string.home_start_day, day.name)
                            GymListRow(
                                title = day.name,
                                subtitle =
                                    pluralStringResource(
                                        R.plurals.exercise_count,
                                        day.exercises.size,
                                        day.exercises.size,
                                    ),
                                onClick = {
                                    if (cycle?.restart(day.id) == null) {
                                        onStartPlanDay(latestVersion, day, selectedGym?.id)
                                    } else {
                                        dayToRestart = day
                                    }
                                },
                                trailing = {
                                    cycle?.let { PlanDayStateLabel(it.dayState(day.id)) }
                                    Icon(
                                        Icons.Outlined.PlayCircle,
                                        contentDescription = startLabel,
                                        tint = MaterialTheme.colorScheme.primary,
                                        modifier = Modifier.size(30.dp),
                                    )
                                },
                            )
                        }
                    }
                }
            }

            val recent =
                state.snapshot.sessions
                    .sortedByDescending { it.startedAt }
                    .take(RECENT_SESSION_COUNT)
            if (recent.isNotEmpty()) {
                item {
                    GymSectionTitle(stringResource(R.string.home_recent_workouts)) {
                        TextButton(onClick = { showHistorySheet = true }) {
                            Text(stringResource(R.string.home_see_all))
                        }
                    }
                }
                items(recent, key = { it.id }) { session ->
                    SessionCard(session, state.snapshot, onClick = { openedSession = session })
                }
            }
        }
    }

    dayToRestart?.let { day ->
        RestartDayDialog(
            day = day,
            restart = cycle?.restart(day.id),
            cycleNumber = cycle?.number ?: 1,
            onStart = {
                dayToRestart = null
                latestVersion?.let { onStartPlanDay(it, day, selectedGym?.id) }
            },
            onDismiss = { dayToRestart = null },
        )
    }

    if (showNewGymDialog) {
        AlertDialog(
            onDismissRequest = {
                showNewGymDialog = false
                newGymName = ""
            },
            title = { Text(stringResource(R.string.gyms_add)) },
            text = {
                OutlinedTextField(
                    value = newGymName,
                    onValueChange = { newGymName = it },
                    label = { Text(stringResource(R.string.gyms_name_label)) },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
            },
            confirmButton = {
                Button(
                    enabled = newGymName.trim().isNotEmpty(),
                    onClick = {
                        store.addGym(newGymName.trim(), selectAsCurrent = true)
                        showNewGymDialog = false
                        newGymName = ""
                    },
                ) {
                    Text(stringResource(R.string.common_add))
                }
            },
            dismissButton = {
                TextButton(
                    onClick = {
                        showNewGymDialog = false
                        newGymName = ""
                    }
                ) {
                    Text(stringResource(R.string.common_cancel))
                }
            },
        )
    }

    if (showCalendarSheet) {
        val start = LocalStartPlannedWorkout.current
        CompositionLocalProvider(
            LocalStartPlannedWorkout provides
                {
                    showCalendarSheet = false
                    start(it)
                }
        ) {
            TrainingCalendarSheet(
                store = store,
                onSelectPlannedWorkout = { plannedPages.openedId = it.id },
                onPlanWorkout = { plannedPages.plan(store.now(), it) },
                // The workout opens above the calendar, which keeps its day and position for the
                // way back.
                onSelectSession = { openedSession = it },
                onDismiss = { showCalendarSheet = false },
            )
        }
    }

    PlannedWorkoutPages(store, plannedPages)

    if (isLoggingWeight) {
        BodyWeightEditorSheet(store, entry = null, onDismiss = { isLoggingWeight = false })
    }

    if (showHistorySheet) {
        WorkoutHistorySheet(store = store, onDismiss = { showHistorySheet = false })
    }

    openedSession?.let { session ->
        SessionDetailSheet(
            store = store,
            session = session,
            onDismiss = { openedSession = null },
        )
    }
}

private const val RECENT_SESSION_COUNT = 5

/** Planned workouts that are shown at once; all of them are in the plans tab. */
private const val PLANNED_WORKOUT_COUNT = 3

/** Days of the current week, filled when trained. Opens the calendar. [footer] follows the days. */
@Composable
private fun WeekCard(
    now: Instant,
    sessions: List<WorkoutSession>,
    onClick: () -> Unit,
    footer: @Composable () -> Unit,
) {
    val weekDays = remember(sessions, now) { TrainingCalendarModel.currentWeekDays(now, sessions) }
    val labels = remember { TrainingCalendarModel.weekdayLabels() }
    val count = weekDays.sumOf { it.sessionCount }
    GymSectionCard(onClick = onClick) {
        Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = stringResource(R.string.home_this_week),
                style = MaterialTheme.typography.titleMedium,
                modifier = Modifier.weight(1f),
            )
            Text(
                text = pluralStringResource(R.plurals.calendar_workout_count, count, count),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            GymChevron()
        }
        Spacer(Modifier.height(12.dp))
        // The count above says the same to TalkBack without reading out 14 numbers and letters.
        Row(modifier = Modifier.fillMaxWidth().clearAndSetSemantics {}) {
            weekDays.forEachIndexed { index, cell ->
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    modifier = Modifier.weight(1f),
                ) {
                    Text(
                        text = labels[index],
                        style = MaterialTheme.typography.labelMedium,
                        color =
                            if (cell.isToday) MaterialTheme.colorScheme.primary
                            else MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Spacer(Modifier.height(6.dp))
                    Box(
                        contentAlignment = Alignment.Center,
                        modifier =
                            Modifier.size(36.dp)
                                .clip(CircleShape)
                                .background(
                                    if (cell.hasSession) GymThemeTokens.SolidGreen
                                    else MaterialTheme.colorScheme.surfaceVariant
                                )
                                .then(
                                    if (cell.isToday)
                                        Modifier.border(
                                            2.dp,
                                            MaterialTheme.colorScheme.primary,
                                            CircleShape,
                                        )
                                    else Modifier
                                ),
                    ) {
                        if (cell.hasSession) {
                            Icon(
                                Icons.Filled.Check,
                                contentDescription = null,
                                tint = Color.White,
                                modifier = Modifier.size(20.dp),
                            )
                        } else {
                            // The circle has a fixed size, so the number must not outgrow it.
                            BarFontScale {
                                Text(
                                    text = "${cell.date.dayOfMonth}",
                                    style = MaterialTheme.typography.labelLarge,
                                    color =
                                        if (cell.isToday) MaterialTheme.colorScheme.primary
                                        else MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            }
                        }
                    }
                }
            }
        }
        footer()
    }
}

/** Pill with the gym of the next workout and a menu to change it. */
@Composable
private fun GymPicker(
    selectedName: String?,
    gyms: List<Gym>,
    onSelect: (UUID?) -> Unit,
    onAdd: () -> Unit,
) {
    var isOpen by remember { mutableStateOf(false) }
    Box {
        Surface(
            onClick = { isOpen = true },
            shape = CircleShape,
            color = MaterialTheme.colorScheme.surfaceVariant,
        ) {
            Row(
                modifier = Modifier.heightIn(min = 40.dp).padding(horizontal = 14.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Icon(
                    Icons.Filled.LocationOn,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.primary,
                    modifier = Modifier.size(18.dp),
                )
                Text(
                    selectedName ?: stringResource(R.string.home_no_gym),
                    style = MaterialTheme.typography.labelLarge,
                )
                Icon(
                    Icons.Filled.UnfoldMore,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.size(16.dp),
                )
            }
        }
        DropdownMenu(expanded = isOpen, onDismissRequest = { isOpen = false }) {
            DropdownMenuItem(
                text = { Text(stringResource(R.string.home_no_gym)) },
                onClick = {
                    isOpen = false
                    onSelect(null)
                },
            )
            gyms.forEach { gym ->
                DropdownMenuItem(
                    text = { Text(gym.name) },
                    onClick = {
                        isOpen = false
                        onSelect(gym.id)
                    },
                )
            }
            GymSectionDivider(verticalPadding = 4.dp)
            DropdownMenuItem(
                text = { Text(stringResource(R.string.gyms_add)) },
                leadingIcon = { Icon(Icons.Filled.Add, contentDescription = null) },
                onClick = {
                    isOpen = false
                    onAdd()
                },
            )
        }
    }
}

@Composable
private fun StartButton(label: String, onClick: () -> Unit) {
    Button(onClick = onClick, modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp)) {
        Icon(Icons.Filled.PlayArrow, contentDescription = null)
        Spacer(Modifier.width(8.dp))
        Text(label, style = MaterialTheme.typography.titleMedium)
    }
}

@Composable
private fun HomeChoiceCard(
    icon: ImageVector,
    title: String,
    subtitle: String,
    onClick: () -> Unit,
) {
    GymSectionCard(contentPadding = PaddingValues(vertical = 4.dp)) {
        GymListRow(
            title = title,
            subtitle = subtitle,
            onClick = onClick,
            leading = { GymIconBadge(icon, size = 40.dp) },
        )
    }
}

/** Says before the start what training a finished day again means for the cycle. */
@Composable
private fun RestartDayDialog(
    day: TrainingDay,
    restart: PlanDayRestart?,
    cycleNumber: Int,
    onStart: () -> Unit,
    onDismiss: () -> Unit,
) {
    val (title, message) =
        when (restart) {
            PlanDayRestart.ALREADY_TRAINED ->
                stringResource(R.string.home_repeat_day_title, day.name) to
                    stringResource(R.string.home_repeat_day_message, cycleNumber)
            PlanDayRestart.MAKES_UP_SKIP ->
                stringResource(R.string.home_make_up_day_title, day.name) to
                    stringResource(R.string.home_make_up_day_message)
            null -> return
        }
    GymConfirmDialog(
        title = title,
        message = message,
        confirmLabel = stringResource(R.string.home_start_day, day.name),
        cancelLabel = stringResource(R.string.common_cancel),
        isDestructive = false,
        onConfirm = onStart,
        onDismiss = onDismiss,
    )
}

/** Names the day left out of the cycle and offers to take the skip back. */
@Composable
private fun SkippedDayRow(dayName: String, onUndo: () -> Unit) {
    val undoLabel = stringResource(R.string.home_undo_skip, dayName)
    Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Icon(
            Icons.Filled.SkipNext,
            contentDescription = null,
            tint = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.size(18.dp),
        )
        Text(
            text = stringResource(R.string.home_day_skipped, dayName),
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier =
                Modifier.weight(1f).padding(horizontal = 6.dp).semantics {
                    liveRegion = LiveRegionMode.Polite
                },
        )
        TextButton(
            onClick = onUndo,
            modifier = Modifier.semantics { contentDescription = undoLabel },
        ) {
            Text(stringResource(R.string.workout_undo))
        }
    }
}

/** Replaces the start buttons while a workout is in progress. */
@Composable
private fun ResumeWorkoutButton(title: String, onClick: () -> Unit) {
    Button(
        onClick = onClick,
        shape = MaterialTheme.shapes.large,
        colors =
            ButtonDefaults.buttonColors(
                containerColor = GymThemeTokens.SolidGreen,
                contentColor = Color.White,
            ),
        contentPadding = PaddingValues(horizontal = 16.dp, vertical = 8.dp),
        modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp),
    ) {
        Icon(Icons.Filled.FitnessCenter, contentDescription = null)
        Column(modifier = Modifier.weight(1f).padding(horizontal = 12.dp)) {
            Text(
                stringResource(R.string.home_resume_workout),
                style = MaterialTheme.typography.titleMedium,
            )
            Text(
                stringResource(R.string.home_in_progress, title),
                style = MaterialTheme.typography.bodySmall,
            )
        }
        Icon(Icons.AutoMirrored.Filled.ArrowForward, contentDescription = null)
    }
}
