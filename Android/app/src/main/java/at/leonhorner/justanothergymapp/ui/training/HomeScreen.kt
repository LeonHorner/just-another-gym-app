package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowForward
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.CalendarMonth
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.FitnessCenter
import androidx.compose.material.icons.filled.LocationOn
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.SkipNext
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.PlanCycle
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.training.TrainingCalendarModel
import at.leonhorner.justanothergymapp.ui.components.CycleProgress
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymSegmentedSelector
import at.leonhorner.justanothergymapp.ui.theme.GymThemeTokens
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.UUID

@Composable
fun HomeScreen(
    store: GymStore,
    /** Title of the workout in progress. While set, the primary button resumes it. */
    activeWorkoutTitle: String?,
    onResumeWorkout: () -> Unit,
    onOpenCreatePlan: () -> Unit,
    onOpenCSVImport: () -> Unit,
    onOpenBackupImport: () -> Unit,
    onStartPlanDay: (PlanVersion, TrainingDay, UUID?) -> Unit,
    onStartFreeWorkout: (UUID?) -> Unit,
) {
    val state by store.state.collectAsState()
    var showGymMenu by remember { mutableStateOf(false) }
    var showNewGymDialog by remember { mutableStateOf(false) }
    var newGymName by remember { mutableStateOf("") }
    var showDayPickerMenu by remember { mutableStateOf(false) }
    var showCalendarSheet by remember { mutableStateOf(false) }
    var openedSession by remember { mutableStateOf<WorkoutSession?>(null) }

    val selectedGym = state.lastSelectedGymId?.let { id -> state.snapshot.gyms.firstOrNull { it.id == id } }
    val activePlan = state.activePlan
    val latestVersion = activePlan?.latestVersion
    val cycle = remember(activePlan, state.snapshot.sessions) {
        activePlan?.let { PlanCycle.status(it, state.snapshot.sessions) }
    }
    val nextDay = cycle?.nextDay
    val dateFormatter = DateTimeFormatter.ofLocalizedDateTime(FormatStyle.MEDIUM, FormatStyle.SHORT)
        .withZone(ZoneId.systemDefault())

    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 120.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        if (state.isEmptyFirstLaunch) {
            item {
                GymSectionCard {
                    Icon(
                        imageVector = Icons.Filled.FitnessCenter,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.primary,
                        modifier = Modifier.size(36.dp),
                    )
                    Spacer(Modifier.height(8.dp))
                    Text(
                        text = stringResource(R.string.home_welcome_title),
                        style = MaterialTheme.typography.headlineSmall.copy(fontWeight = FontWeight.Bold),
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
                        title = stringResource(R.string.home_start_free),
                        subtitle = stringResource(R.string.home_start_free_sub),
                        onClick = { onStartFreeWorkout(selectedGym?.id) },
                    )
                }
            }
            item {
                HomeChoiceCard(
                    title = stringResource(R.string.plans_new),
                    subtitle = stringResource(R.string.home_create_plan_sub),
                    onClick = onOpenCreatePlan,
                )
            }
            item {
                HomeChoiceCard(
                    title = stringResource(R.string.settings_import_csv),
                    subtitle = stringResource(R.string.home_import_csv_sub),
                    onClick = onOpenCSVImport,
                )
            }
            item {
                HomeChoiceCard(
                    title = stringResource(R.string.settings_import_backup),
                    subtitle = stringResource(R.string.home_import_backup_sub),
                    onClick = onOpenBackupImport,
                )
            }
        } else {
            // Clickable Gym selector pill
            item {
                Box {
                    Surface(
                        shape = RoundedCornerShape(999.dp),
                        color = MaterialTheme.colorScheme.surface,
                        tonalElevation = 2.dp,
                        modifier = Modifier.clickable { showGymMenu = true },
                    ) {
                        Row(
                            modifier = Modifier.padding(horizontal = 14.dp, vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Icon(
                                Icons.Filled.LocationOn,
                                contentDescription = null,
                                tint = MaterialTheme.colorScheme.primary,
                                modifier = Modifier.size(18.dp),
                            )
                            Spacer(Modifier.width(6.dp))
                            Text(
                                text = selectedGym?.name ?: stringResource(R.string.home_no_gym),
                                style = MaterialTheme.typography.labelLarge,
                            )
                        }
                    }

                    DropdownMenu(expanded = showGymMenu, onDismissRequest = { showGymMenu = false }) {
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.home_no_gym)) },
                            onClick = {
                                store.setLastSelectedGym(null)
                                showGymMenu = false
                            },
                        )
                        state.snapshot.gyms.forEach { gym ->
                            DropdownMenuItem(
                                text = { Text(gym.name) },
                                onClick = {
                                    store.setLastSelectedGym(gym.id)
                                    showGymMenu = false
                                },
                            )
                        }
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.gyms_add)) },
                            leadingIcon = { Icon(Icons.Filled.Add, contentDescription = null) },
                            onClick = {
                                showGymMenu = false
                                showNewGymDialog = true
                            },
                        )
                    }
                }
            }

            // Next training day hero card
            item {
                GymSectionCard {
                    if (activePlan != null && latestVersion != null && cycle != null && nextDay != null) {
                        Text(
                            text = activePlan.name,
                            style = MaterialTheme.typography.labelMedium,
                            color = MaterialTheme.colorScheme.primary,
                        )
                        Spacer(Modifier.height(4.dp))
                        Text(
                            text = nextDay.name,
                            style = MaterialTheme.typography.headlineSmall.copy(fontWeight = FontWeight.Bold),
                        )
                        Spacer(Modifier.height(4.dp))
                        Text(
                            text = stringResource(R.string.home_exercise_count, nextDay.exercises.size),
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                        Spacer(Modifier.height(4.dp))
                        CycleProgress(cycle)
                        Spacer(Modifier.height(14.dp))
                        if (activeWorkoutTitle != null) {
                            ResumeWorkoutButton(activeWorkoutTitle, onResumeWorkout)
                        } else {
                            Button(
                                onClick = { onStartPlanDay(latestVersion, nextDay, selectedGym?.id) },
                                modifier = Modifier.fillMaxWidth().height(50.dp),
                            ) {
                                Icon(Icons.Filled.PlayArrow, contentDescription = null)
                                Spacer(Modifier.width(6.dp))
                                Text(stringResource(R.string.home_start_workout))
                            }
                            Spacer(Modifier.height(8.dp))
                            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                Box(modifier = Modifier.weight(1f)) {
                                    OutlinedButton(
                                        onClick = { showDayPickerMenu = true },
                                        modifier = Modifier.fillMaxWidth(),
                                    ) {
                                        Text(stringResource(R.string.home_choose_day))
                                    }
                                    DropdownMenu(expanded = showDayPickerMenu, onDismissRequest = { showDayPickerMenu = false }) {
                                        latestVersion.days.forEach { day ->
                                            DropdownMenuItem(
                                                text = { Text(day.name) },
                                                onClick = {
                                                    showDayPickerMenu = false
                                                    onStartPlanDay(latestVersion, day, selectedGym?.id)
                                                },
                                            )
                                        }
                                    }
                                }
                                OutlinedButton(
                                    onClick = { onStartFreeWorkout(selectedGym?.id) },
                                    modifier = Modifier.weight(1f),
                                ) {
                                    Text(stringResource(R.string.home_free_short))
                                }
                            }
                            TextButton(
                                onClick = { store.skipTrainingDay(nextDay.id, activePlan.id) },
                                modifier = Modifier.fillMaxWidth(),
                            ) {
                                Icon(Icons.Filled.SkipNext, contentDescription = null)
                                Spacer(Modifier.width(6.dp))
                                Text(stringResource(R.string.home_skip_day, nextDay.name))
                            }
                        }
                        cycle.undoableSkip?.let { skip ->
                            SkippedDayRow(
                                dayName = latestVersion.days.firstOrNull { it.id == skip.trainingDayId }?.name.orEmpty(),
                                onUndo = { store.undoSkippedDay(skip.id, activePlan.id) },
                            )
                        }
                    } else {
                        Text(
                            text = stringResource(R.string.home_start_free),
                            style = MaterialTheme.typography.titleLarge.copy(fontWeight = FontWeight.Bold),
                        )
                        Spacer(Modifier.height(4.dp))
                        Text(
                            text = stringResource(R.string.home_start_free_sub),
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                        Spacer(Modifier.height(12.dp))
                        if (activeWorkoutTitle != null) {
                            ResumeWorkoutButton(activeWorkoutTitle, onResumeWorkout)
                        } else {
                            Button(
                                onClick = { onStartFreeWorkout(selectedGym?.id) },
                                modifier = Modifier.fillMaxWidth().height(50.dp),
                            ) {
                                Icon(Icons.Filled.PlayArrow, contentDescription = null)
                                Spacer(Modifier.width(6.dp))
                                Text(stringResource(R.string.home_start_free))
                            }
                        }
                        Spacer(Modifier.height(6.dp))
                        TextButton(onClick = onOpenCreatePlan, modifier = Modifier.fillMaxWidth()) {
                            Text(stringResource(R.string.plans_new))
                        }
                    }
                }
            }

            // Clickable week strip -> opens monthly calendar with green dots
            item {
                val weekDays = remember(state.snapshot.sessions) {
                    TrainingCalendarModel.currentWeekDays(store.now(), state.snapshot.sessions)
                }
                val labels = remember { TrainingCalendarModel.weekdayLabels() }
                GymSectionCard(
                    modifier = Modifier.clickable { showCalendarSheet = true },
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Filled.CalendarMonth, contentDescription = null, tint = MaterialTheme.colorScheme.primary)
                            Spacer(Modifier.width(6.dp))
                            Text(
                                text = stringResource(R.string.home_this_week),
                                style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
                            )
                        }
                        Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    Spacer(Modifier.height(12.dp))
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                        weekDays.forEachIndexed { idx, cell ->
                            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                Text(
                                    text = labels[idx],
                                    style = MaterialTheme.typography.labelSmall,
                                    color = if (cell.isToday) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                                Spacer(Modifier.height(4.dp))
                                Text(
                                    text = "${cell.date.dayOfMonth}",
                                    style = MaterialTheme.typography.bodyMedium.copy(
                                        fontWeight = if (cell.isToday) FontWeight.Bold else FontWeight.Normal,
                                    ),
                                    color = if (cell.isToday) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface,
                                )
                                Spacer(Modifier.height(4.dp))
                                Box(
                                    modifier = Modifier
                                        .size(6.dp)
                                        .clip(CircleShape)
                                        .background(
                                            if (cell.hasSession) GymThemeTokens.CompletedTextLight
                                            else Color.Transparent,
                                        ),
                                )
                            }
                        }
                    }
                }
            }

            // Recent workouts
            val recent = state.snapshot.sessions.sortedByDescending { it.startedAt }.take(5)
            if (recent.isNotEmpty()) {
                item {
                    Text(
                        text = stringResource(R.string.home_recent_workouts).uppercase(),
                        style = MaterialTheme.typography.labelMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.padding(start = 12.dp),
                    )
                }
                items(recent, key = { it.id }) { session ->
                    GymSectionCard(modifier = Modifier.clickable { openedSession = session }) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(
                                    text = workoutTitle(session, state.snapshot),
                                    style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
                                )
                                Text(
                                    text = "${dateFormatter.format(session.startedAt)}\n${stringResource(R.string.home_exercise_count, session.exercises.size)} · ${
                                        AppFormatting.formatDuration(session.durationSeconds)
                                    }",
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
                ) { Text(stringResource(R.string.common_add)) }
            },
            dismissButton = {
                TextButton(onClick = {
                    showNewGymDialog = false
                    newGymName = ""
                }) { Text(stringResource(R.string.common_cancel)) }
            },
        )
    }

    if (showCalendarSheet) {
        TrainingCalendarSheet(
            store = store,
            onSelectSession = { session ->
                showCalendarSheet = false
                openedSession = session
            },
            onDismiss = { showCalendarSheet = false },
        )
    }

    openedSession?.let { session ->
        SessionDetailSheet(
            store = store,
            session = session,
            onDismiss = { openedSession = null },
        )
    }
}

@Composable
private fun HomeChoiceCard(
    title: String,
    subtitle: String,
    onClick: () -> Unit,
) {
    GymSectionCard(modifier = Modifier.clickable(onClick = onClick)) {
        Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Column(modifier = Modifier.weight(1f)) {
                Text(title, style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold))
                Spacer(Modifier.height(2.dp))
                Text(subtitle, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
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
            modifier = Modifier
                .weight(1f)
                .padding(horizontal = 6.dp)
                .semantics { liveRegion = LiveRegionMode.Polite },
        )
        TextButton(onClick = onUndo, modifier = Modifier.semantics { contentDescription = undoLabel }) {
            Text(stringResource(R.string.workout_undo))
        }
    }
}

/** Replaces the start buttons while a workout is in progress. */
@Composable
private fun ResumeWorkoutButton(title: String, onClick: () -> Unit) {
    Button(
        onClick = onClick,
        shape = RoundedCornerShape(16.dp),
        colors = ButtonDefaults.buttonColors(containerColor = GymThemeTokens.FinishedBackground, contentColor = Color.White),
        contentPadding = PaddingValues(horizontal = 16.dp, vertical = 8.dp),
        modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp),
    ) {
        Icon(Icons.Filled.FitnessCenter, contentDescription = null)
        Column(modifier = Modifier.weight(1f).padding(horizontal = 12.dp)) {
            Text(stringResource(R.string.home_resume_workout), style = MaterialTheme.typography.titleMedium)
            Text(stringResource(R.string.home_in_progress, title), style = MaterialTheme.typography.bodySmall)
        }
        Icon(Icons.AutoMirrored.Filled.ArrowForward, contentDescription = null)
    }
}
