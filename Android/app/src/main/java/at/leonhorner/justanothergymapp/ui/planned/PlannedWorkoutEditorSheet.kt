package at.leonhorner.justanothergymapp.ui.planned

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CalendarMonth
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.SelectableDates
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.mutableStateSetOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.PlannedWorkout
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.PlannedWorkoutDraft
import at.leonhorner.justanothergymapp.ui.components.ExercisePickerSheet
import at.leonhorner.justanothergymapp.ui.components.GymFullScreenSheet
import at.leonhorner.justanothergymapp.ui.components.GymPickerRow
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.plans.ExerciseKey
import at.leonhorner.justanothergymapp.ui.plans.PlanExerciseRows
import at.leonhorner.justanothergymapp.ui.plans.PlanRemoval
import at.leonhorner.justanothergymapp.ui.plans.PlanUndoBanner
import at.leonhorner.justanothergymapp.ui.plans.exerciseKey
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZoneOffset
import java.util.UUID

/** Creates a planned single workout or changes the stored one with the same id as [workout]. */
@Composable
fun PlannedWorkoutEditorSheet(store: GymStore, workout: PlannedWorkout, onDismiss: () -> Unit) {
    val state by store.state.collectAsState()
    val today = remember { store.now().atZone(ZoneId.systemDefault()).toLocalDate() }
    val isNew = remember {
        store.state.value.snapshot.plannedWorkouts.none { it.id == workout.id }
    }
    val initial = remember { PlannedWorkoutDraft(workout) }
    var draft by remember { mutableStateOf(initial) }
    var removal by remember { mutableStateOf<PlanRemoval?>(null) }
    var isPickingExercise by remember { mutableStateOf(false) }
    val openExercises = remember { mutableStateSetOf<ExerciseKey>() }

    GymFullScreenSheet(
        title = stringResource(if (isNew) R.string.planned_new else R.string.planned_edit),
        onDismiss = onDismiss,
        hasUnsavedChanges = draft != initial,
        closeLabel = stringResource(R.string.common_cancel),
        actions = {
            TextButton(
                enabled = draft.isValid,
                onClick = {
                    store.savePlannedWorkout(draft.toWorkout())
                    onDismiss()
                },
            ) {
                Text(stringResource(R.string.common_save), fontWeight = FontWeight.SemiBold)
            }
        },
        bottomBar = {
            PlanUndoBanner(
                removal = removal,
                draft = draft.plan,
                onUndo = {
                    draft = draft.copy(plan = it)
                    removal = null
                },
                onDismiss = { removal = null },
            )
        },
    ) { innerPadding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize().padding(innerPadding),
            contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(20.dp),
        ) {
            item(key = "details") {
                GymSectionCard(contentPadding = PaddingValues(vertical = 12.dp)) {
                    OutlinedTextField(
                        value = draft.name,
                        onValueChange = { draft = draft.copy(name = it) },
                        label = { Text(stringResource(R.string.planned_name)) },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp),
                    )
                    DayRows(
                        day = draft.day,
                        initialDay = initial.day ?: today,
                        today = today,
                        onChange = { draft = draft.copy(day = it) },
                    )
                    // Inactive gyms are not offered, unless one is already chosen.
                    val gyms = state.snapshot.gyms.filter { !it.isInactive || it.id == draft.gymId }
                    if (gyms.isNotEmpty()) {
                        GymPickerRow(
                            label = stringResource(R.string.planned_gym),
                            options = listOf<UUID?>(null) + gyms.map { it.id },
                            selected = draft.gymId,
                            name = { id ->
                                gyms.firstOrNull { it.id == id }?.name
                                    ?: stringResource(R.string.planned_gym_at_start)
                            },
                            onSelect = { draft = draft.copy(gymId = it) },
                        )
                    }
                    OutlinedTextField(
                        value = draft.note,
                        onValueChange = { draft = draft.copy(note = it) },
                        label = { Text(stringResource(R.string.plans_note)) },
                        modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp),
                    )
                }
            }
            item(key = "exercises") {
                GymSectionCard(
                    header = stringResource(R.string.tab_exercises),
                    contentPadding = PaddingValues(0.dp),
                ) {
                    PlanExerciseRows(
                        draft = draft.plan,
                        dayIndex = 0,
                        exercises = state.snapshot.exercises,
                        openExercises = openExercises,
                        onChange = { draft = draft.copy(plan = it) },
                        onRemove = { changed ->
                            removal =
                                PlanRemoval(
                                    R.string.workout_exercise_removed,
                                    before = draft.plan.days,
                                    after = changed.days,
                                )
                            draft = draft.copy(plan = changed)
                        },
                        onAddExercise = { isPickingExercise = true },
                    )
                }
            }
        }
    }

    if (isPickingExercise) {
        fun add(exercise: Exercise) {
            val plan = draft.plan.addExercise(dayIndex = 0, exercise.id)
            draft = draft.copy(plan = plan)
            // A new exercise usually needs its sets and repetitions adjusted.
            openExercises += exerciseKey(plan.days[0], plan.days[0].exercises.lastIndex)
            isPickingExercise = false
        }
        ExercisePickerSheet(
            snapshot = state.snapshot,
            gymId = draft.gymId ?: state.lastSelectedGymId,
            onPick = ::add,
            onCreateNew = { name -> add(store.saveExercise(Exercise(name = name.trim()))) },
            onDismiss = { isPickingExercise = false },
        )
    }
}

/** Switch for the date and, while it is on, the chosen day. */
@Composable
private fun DayRows(
    day: LocalDate?,
    /** Chosen when the date is switched on. */
    initialDay: LocalDate,
    today: LocalDate,
    onChange: (LocalDate?) -> Unit,
) {
    var showsDatePicker by remember { mutableStateOf(false) }
    Row(
        modifier =
            Modifier.fillMaxWidth()
                .toggleable(
                    value = day != null,
                    role = Role.Switch,
                    onValueChange = { onChange(if (it) initialDay else null) },
                )
                .heightIn(min = 56.dp)
                .padding(horizontal = 16.dp, vertical = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text = stringResource(R.string.body_weight_date),
            style = MaterialTheme.typography.bodyLarge,
            modifier = Modifier.weight(1f),
        )
        Switch(checked = day != null, onCheckedChange = null)
    }
    if (day == null) return
    Row(
        modifier = Modifier.padding(start = 16.dp, end = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text = stringResource(R.string.planned_day),
            style = MaterialTheme.typography.bodyLarge,
            modifier = Modifier.weight(1f),
        )
        TextButton(onClick = { showsDatePicker = true }) {
            Icon(
                Icons.Filled.CalendarMonth,
                contentDescription = null,
                modifier = Modifier.padding(end = 6.dp),
            )
            Text(plannedDay(day, today))
        }
    }
    if (showsDatePicker) {
        PlannedDayDialog(
            selected = day,
            today = today,
            onSelect = {
                onChange(it)
                showsDatePicker = false
            },
            onDismiss = { showsDatePicker = false },
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun PlannedDayDialog(
    selected: LocalDate,
    today: LocalDate,
    onSelect: (LocalDate) -> Unit,
    onDismiss: () -> Unit,
) {
    // The date picker works with midnight in UTC, whatever the time zone of the device is.
    val days = PlannedWorkoutDraft.selectableDays(today, selected)
    val years = days.start.year..days.endInclusive.year
    val pickerState =
        rememberDatePickerState(
            initialSelectedDateMillis =
                selected.atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli(),
            yearRange = years,
            selectableDates =
                object : SelectableDates {
                    override fun isSelectableDate(utcTimeMillis: Long): Boolean =
                        utcDay(utcTimeMillis) in days

                    override fun isSelectableYear(year: Int): Boolean = year in years
                },
        )
    DatePickerDialog(
        onDismissRequest = onDismiss,
        confirmButton = {
            TextButton(onClick = { pickerState.selectedDateMillis?.let { onSelect(utcDay(it)) } }) {
                Text(stringResource(R.string.common_ok))
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text(stringResource(R.string.common_cancel)) }
        },
    ) {
        DatePicker(state = pickerState)
    }
}

private fun utcDay(millis: Long): LocalDate =
    Instant.ofEpochMilli(millis).atZone(ZoneOffset.UTC).toLocalDate()
