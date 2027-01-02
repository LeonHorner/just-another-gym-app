package at.leonhorner.justanothergymapp.ui.planned

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material3.Button
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.PlanDayState
import at.leonhorner.justanothergymapp.core.model.PlannedWorkout
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.ui.components.GymConfirmDialog
import at.leonhorner.justanothergymapp.ui.components.GymFullScreenSheet
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.PlanDayStateLabel
import at.leonhorner.justanothergymapp.ui.exercises.ExerciseDetailSheet
import at.leonhorner.justanothergymapp.ui.plans.PlannedExerciseRows
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.UUID

/** Which page, editor or dialog of a planned single workout is open. */
class PlannedWorkoutPagesState {
    var openedId by mutableStateOf<UUID?>(null)
    var edited by mutableStateOf<PlannedWorkout?>(null)
    var toDelete by mutableStateOf<PlannedWorkout?>(null)

    /** Opens the editor with a new workout. */
    fun plan(now: Instant, day: LocalDate? = null) {
        edited = PlannedWorkout(name = "", day = day, createdAt = now)
    }

    /** Opens the editor with a copy that is not done yet. */
    fun planAgain(workout: PlannedWorkout, now: Instant) {
        edited = workout.duplicated(createdAt = now)
    }
}

/** The pages that [pages] has open, above the screen that calls this. */
@Composable
fun PlannedWorkoutPages(store: GymStore, pages: PlannedWorkoutPagesState) {
    val state by store.state.collectAsState()
    var openedExerciseId by remember { mutableStateOf<UUID?>(null) }

    state.snapshot.plannedWorkouts
        .firstOrNull { it.id == pages.openedId }
        ?.let { workout ->
            // The running workout must not be hidden behind the page.
            val start = LocalStartPlannedWorkout.current
            CompositionLocalProvider(
                LocalStartPlannedWorkout provides
                    {
                        pages.openedId = null
                        start(it)
                    }
            ) {
                PlannedWorkoutDetailSheet(
                    store = store,
                    workout = workout,
                    pages = pages,
                    onOpenExercise = { openedExerciseId = it },
                )
            }
        }

    pages.edited?.let { workout ->
        PlannedWorkoutEditorSheet(store, workout, onDismiss = { pages.edited = null })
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

    pages.toDelete?.let { workout ->
        GymConfirmDialog(
            title = stringResource(R.string.plans_delete_title, workout.name),
            message = stringResource(R.string.plans_delete_message),
            confirmLabel = stringResource(R.string.common_delete),
            cancelLabel = stringResource(R.string.common_cancel),
            onConfirm = {
                store.deletePlannedWorkout(workout.id)
                pages.toDelete = null
                pages.openedId = null
            },
            onDismiss = { pages.toDelete = null },
        )
    }
}

/** Page of a planned single workout with everything that is planned for it. */
@Composable
private fun PlannedWorkoutDetailSheet(
    store: GymStore,
    workout: PlannedWorkout,
    pages: PlannedWorkoutPagesState,
    onOpenExercise: (UUID) -> Unit,
) {
    val state by store.state.collectAsState()
    GymFullScreenSheet(
        title = workout.name,
        onDismiss = { pages.openedId = null },
        actions = {
            if (!workout.isCompleted) {
                IconButton(onClick = { pages.edited = workout }) {
                    Icon(
                        Icons.Filled.Edit,
                        contentDescription = stringResource(R.string.planned_edit),
                    )
                }
            }
            PlannedWorkoutMenu(
                name = workout.name,
                onDuplicate = { pages.planAgain(workout, store.now()) },
                onDelete = { pages.toDelete = workout },
            )
        },
    ) { innerPadding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize().padding(innerPadding),
            contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(20.dp),
        ) {
            item(key = "details") {
                GymSectionCard {
                    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        if (workout.isCompleted) {
                            PlannedWorkoutCompletedLabel(workout)
                        } else {
                            val today = store.now().atZone(ZoneId.systemDefault()).toLocalDate()
                            DetailRow(
                                stringResource(R.string.body_weight_date),
                                workout.day?.let { plannedDay(it, today) }
                                    ?: stringResource(R.string.planned_undated),
                            )
                        }
                        state.snapshot.gyms
                            .firstOrNull { it.id == workout.gymId }
                            ?.let { DetailRow(stringResource(R.string.planned_gym), it.name) }
                        workout.note?.let { Text(it, style = MaterialTheme.typography.bodyMedium) }
                    }
                }
            }
            item(key = "start") { MainButton(workout) { pages.planAgain(workout, store.now()) } }
            item(key = "exercises") {
                GymSectionCard(
                    header = stringResource(R.string.tab_exercises),
                    contentPadding = PaddingValues(0.dp),
                ) {
                    if (workout.exercises.isEmpty()) {
                        Text(
                            text = stringResource(R.string.planned_no_exercises),
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.padding(16.dp),
                        )
                    }
                    PlannedExerciseRows(
                        workout.exercises,
                        state.snapshot.exercises,
                        onOpenExercise,
                        showsNotes = true,
                    )
                }
            }
        }
    }
}

@Composable
private fun DetailRow(label: String, value: String) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, style = MaterialTheme.typography.bodyLarge)
        Text(
            text = value,
            style = MaterialTheme.typography.bodyLarge,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = TextAlign.End,
            modifier = Modifier.weight(1f),
        )
    }
}

/** Starts the workout, or plans one that is done again. */
@Composable
private fun MainButton(workout: PlannedWorkout, onPlanAgain: () -> Unit) {
    val start = LocalStartPlannedWorkout.current
    val modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp)
    Column(
        modifier = Modifier.fillMaxWidth(),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        when {
            workout.isCompleted ->
                FilledTonalButton(onClick = onPlanAgain, modifier = modifier) {
                    Text(
                        stringResource(R.string.planned_again),
                        style = MaterialTheme.typography.titleMedium,
                    )
                }
            LocalRunningPlannedWorkoutId.current == workout.id ->
                PlanDayStateLabel(PlanDayState.RUNNING)
            else ->
                Button(onClick = { start(workout) }, modifier = modifier) {
                    Icon(Icons.Filled.PlayArrow, contentDescription = null)
                    Spacer(Modifier.width(8.dp))
                    Text(
                        stringResource(R.string.planned_start_now),
                        style = MaterialTheme.typography.titleMedium,
                    )
                }
        }
        if (!workout.isCompleted) {
            Text(
                text = stringResource(R.string.planned_cycle_hint),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                textAlign = TextAlign.Center,
            )
        }
    }
}

@Composable
private fun PlannedWorkoutMenu(name: String, onDuplicate: () -> Unit, onDelete: () -> Unit) {
    var isOpen by remember { mutableStateOf(false) }
    Box {
        IconButton(onClick = { isOpen = true }) {
            Icon(
                Icons.Filled.MoreVert,
                contentDescription = stringResource(R.string.plans_actions_of, name),
            )
        }
        DropdownMenu(expanded = isOpen, onDismissRequest = { isOpen = false }) {
            DropdownMenuItem(
                text = { Text(stringResource(R.string.planned_duplicate)) },
                leadingIcon = { Icon(Icons.Filled.ContentCopy, contentDescription = null) },
                onClick = {
                    isOpen = false
                    onDuplicate()
                },
            )
            DropdownMenuItem(
                text = {
                    Text(
                        stringResource(R.string.planned_delete),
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
                    onDelete()
                },
            )
        }
    }
}
