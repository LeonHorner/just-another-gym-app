package at.leonhorner.justanothergymapp.ui.plans

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.ArrowDownward
import androidx.compose.material.icons.filled.ArrowUpward
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Link
import androidx.compose.material.icons.filled.LinkOff
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material3.Button
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.FilledTonalIconButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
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
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.isLinkedToNext
import at.leonhorner.justanothergymapp.core.model.supersetLabels
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.PlanDraft
import at.leonhorner.justanothergymapp.ui.components.ExercisePickerSheet
import at.leonhorner.justanothergymapp.ui.components.GymFilterChip
import at.leonhorner.justanothergymapp.ui.components.GymFullScreenSheet
import at.leonhorner.justanothergymapp.ui.components.GymOutlinedButton
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymSectionDivider
import at.leonhorner.justanothergymapp.ui.components.UndoBanner

/** Longest duration offered; an imported plan can have a longer one. */
private const val MAX_DURATION_CYCLES = 52

/** Offered until the days change again, so that undoing never overwrites later edits. */
private data class PlanRemoval(
    val messageId: Int,
    val before: List<PlanDraft.Day>,
    val after: List<PlanDraft.Day>,
)

@Composable
fun PlanEditorSheet(
    store: GymStore,
    existingPlan: Plan?,
    onDismiss: () -> Unit,
) {
    val state by store.state.collectAsState()
    val resources = LocalResources.current
    val initial = remember {
        PlanDraft.of(existingPlan, resources.getString(R.string.plans_day_header, 1))
    }
    var draft by remember { mutableStateOf(initial) }
    var removal by remember { mutableStateOf<PlanRemoval?>(null) }
    var pickExerciseForDayIndex by remember { mutableStateOf<Int?>(null) }

    fun remove(messageId: Int, changed: PlanDraft) {
        removal = PlanRemoval(messageId, before = draft.days, after = changed.days)
        draft = changed
    }

    fun save() {
        val version =
            draft.toVersion(
                createdAt = store.now(),
                reasonFallback =
                    resources.getString(
                        if (existingPlan == null) R.string.plans_reason_initial
                        else R.string.plans_reason_edited
                    ),
                dayFallback = { resources.getString(R.string.plans_day_header, it + 1) },
            )
        if (existingPlan == null) {
            val created = store.createPlan(draft.name.trim(), version, draft.durationCycles)
            store.setActivePlan(created.id)
        } else {
            if (draft.needsNewVersion(initial)) {
                store.appendPlanVersion(version, existingPlan.id, newName = draft.name.trim())
            }
            store.setPlanDuration(draft.durationCycles, existingPlan.id)
        }
        onDismiss()
    }

    GymFullScreenSheet(
        title =
            stringResource(
                if (existingPlan == null) R.string.plans_new else R.string.plans_edit_title
            ),
        onDismiss = onDismiss,
        hasUnsavedChanges = draft != initial,
        closeLabel = stringResource(R.string.common_cancel),
        actions = {
            TextButton(enabled = draft.isValid, onClick = ::save) {
                Text(stringResource(R.string.common_save), fontWeight = FontWeight.SemiBold)
            }
        },
        bottomBar = {
            removal
                ?.takeIf { it.after == draft.days }
                ?.let { current ->
                    Box(modifier = Modifier.navigationBarsPadding()) {
                        UndoBanner(
                            message = stringResource(current.messageId),
                            onUndo = {
                                draft = draft.copy(days = current.before)
                                removal = null
                            },
                            onDismiss = { removal = null },
                        )
                    }
                }
        },
    ) { innerPadding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize().padding(innerPadding),
            contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            item {
                GymSectionCard {
                    OutlinedTextField(
                        value = draft.name,
                        onValueChange = { draft = draft.copy(name = it) },
                        label = { Text(stringResource(R.string.plans_name_label)) },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                    )
                    Spacer(Modifier.height(8.dp))
                    DurationSelector(draft.durationCycles) {
                        draft = draft.copy(durationCycles = it)
                    }
                    if (existingPlan != null) {
                        Spacer(Modifier.height(8.dp))
                        OutlinedTextField(
                            value = draft.reason,
                            onValueChange = { draft = draft.copy(reason = it) },
                            label = { Text(stringResource(R.string.plans_reason_label)) },
                            singleLine = true,
                            modifier = Modifier.fillMaxWidth(),
                        )
                    }
                }
            }

            itemsIndexed(draft.days, key = { _, day -> day.id }) { dayIndex, day ->
                GymSectionCard(header = stringResource(R.string.plans_day_header, dayIndex + 1)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        OutlinedTextField(
                            value = day.name,
                            onValueChange = { name ->
                                draft = draft.updateDay(dayIndex) { it.copy(name = name) }
                            },
                            label = { Text(stringResource(R.string.plans_day_name_label)) },
                            singleLine = true,
                            modifier = Modifier.weight(1f),
                        )
                        MoveAndRemoveButtons(
                            index = dayIndex,
                            count = draft.days.size,
                            canRemove = draft.days.size > 1,
                            onMove = { draft = draft.moveDay(dayIndex, it) },
                            onRemove = {
                                remove(R.string.plans_day_removed, draft.removeDay(dayIndex))
                            },
                        )
                    }

                    val labels = day.exercises.supersetLabels()
                    day.exercises.forEachIndexed { exerciseIndex, exercise ->
                        val name =
                            state.snapshot.exercises
                                .firstOrNull { it.id == exercise.exerciseId }
                                ?.name ?: "—"
                        if (exerciseIndex == 0) {
                            GymSectionDivider()
                        } else {
                            SupersetLink(
                                isLinked = day.exercises.isLinkedToNext(exerciseIndex - 1)
                            ) {
                                draft = draft.toggleSupersetWithNext(dayIndex, exerciseIndex - 1)
                            }
                        }
                        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Text(
                                    text = "${labels[exerciseIndex]}. $name",
                                    style = MaterialTheme.typography.titleSmall,
                                    modifier = Modifier.weight(1f),
                                )
                                MoveAndRemoveButtons(
                                    index = exerciseIndex,
                                    count = day.exercises.size,
                                    canRemove = true,
                                    onMove = {
                                        draft =
                                            draft.moveExercise(
                                                dayIndex,
                                                exerciseIndex,
                                                later = it > exerciseIndex,
                                            )
                                    },
                                    onRemove = {
                                        remove(
                                            R.string.workout_exercise_removed,
                                            draft.removeExercise(dayIndex, exerciseIndex),
                                        )
                                    },
                                )
                            }
                            PlanExerciseFields(exercise) { changed ->
                                draft = draft.updateExercise(dayIndex, exerciseIndex) { changed }
                            }
                        }
                    }

                    Spacer(Modifier.height(10.dp))
                    GymOutlinedButton(
                        onClick = { pickExerciseForDayIndex = dayIndex },
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Icon(Icons.Filled.Add, contentDescription = null)
                        Spacer(Modifier.width(6.dp))
                        Text(stringResource(R.string.plans_add_exercise))
                    }
                }
            }

            item {
                Button(
                    onClick = {
                        val name =
                            resources.getString(R.string.plans_day_header, draft.days.size + 1)
                        draft = draft.copy(days = draft.days + PlanDraft.Day(name = name))
                    },
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Icon(Icons.Filled.Add, contentDescription = null)
                    Spacer(Modifier.width(6.dp))
                    Text(stringResource(R.string.plans_add_day))
                }
            }
        }
    }

    pickExerciseForDayIndex?.let { dayIndex ->
        fun add(exercise: Exercise) {
            draft =
                draft.updateDay(dayIndex) {
                    it.copy(exercises = it.exercises + PlanDraft.Exercise(exerciseId = exercise.id))
                }
            pickExerciseForDayIndex = null
        }
        ExercisePickerSheet(
            snapshot = state.snapshot,
            gymId = state.lastSelectedGymId,
            onPick = ::add,
            onCreateNew = { name -> add(store.saveExercise(Exercise(name = name.trim()))) },
            onDismiss = { pickExerciseForDayIndex = null },
        )
    }
}

/** Planned number of cycles, with the plan running until the user changes it as the default. */
@Composable
private fun DurationSelector(cycles: Int?, onSelect: (Int?) -> Unit) {
    var expanded by remember { mutableStateOf(false) }

    @Composable
    fun label(value: Int?) =
        if (value == null) stringResource(R.string.plans_duration_unlimited)
        else pluralStringResource(R.plurals.plans_cycle_count, value, value)

    Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Column(modifier = Modifier.weight(1f)) {
            Text(
                stringResource(R.string.plans_duration),
                style = MaterialTheme.typography.bodyLarge,
            )
            Text(
                text = stringResource(R.string.plans_duration_hint),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        Spacer(Modifier.width(8.dp))
        Box {
            GymOutlinedButton(onClick = { expanded = true }) { Text(label(cycles)) }
            // Opens with the current duration in view, one row below the top edge.
            val rowHeight = with(LocalDensity.current) { 48.dp.roundToPx() }
            val scrollState =
                remember(expanded) { ScrollState(rowHeight * ((cycles ?: 0) - 1).coerceAtLeast(0)) }
            DropdownMenu(
                expanded = expanded,
                onDismissRequest = { expanded = false },
                modifier = Modifier.heightIn(max = 360.dp),
                scrollState = scrollState,
            ) {
                (listOf(null) + (1..maxOf(MAX_DURATION_CYCLES, cycles ?: 0))).forEach { value ->
                    DropdownMenuItem(
                        text = { Text(label(value)) },
                        trailingIcon = {
                            if (value == cycles) {
                                Icon(
                                    Icons.Filled.Check,
                                    contentDescription = null,
                                    tint = MaterialTheme.colorScheme.primary,
                                )
                            }
                        },
                        modifier = Modifier.semantics { selected = value == cycles },
                        onClick = {
                            onSelect(value)
                            expanded = false
                        },
                    )
                }
            }
        }
    }
}

@Composable
private fun MoveAndRemoveButtons(
    index: Int,
    count: Int,
    canRemove: Boolean,
    onMove: (Int) -> Unit,
    onRemove: () -> Unit,
) {
    IconButton(enabled = index > 0, onClick = { onMove(index - 1) }) {
        Icon(Icons.Filled.ArrowUpward, contentDescription = stringResource(R.string.common_move_up))
    }
    IconButton(enabled = index < count - 1, onClick = { onMove(index + 1) }) {
        Icon(
            Icons.Filled.ArrowDownward,
            contentDescription = stringResource(R.string.common_move_down),
        )
    }
    IconButton(enabled = canRemove, onClick = onRemove) {
        Icon(Icons.Filled.Delete, contentDescription = stringResource(R.string.common_delete))
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun PlanExerciseFields(
    exercise: PlanDraft.Exercise,
    onChange: (PlanDraft.Exercise) -> Unit,
) {
    SetCountRow(
        text =
            pluralStringResource(
                R.plurals.plans_warmup_sets_count,
                exercise.warmUpSets,
                exercise.warmUpSets,
            ),
        count = exercise.warmUpSets,
        range = 0..5,
        fewerLabel = stringResource(R.string.plans_fewer_warmup_sets),
        moreLabel = stringResource(R.string.plans_more_warmup_sets),
        onChange = { onChange(exercise.copy(warmUpSets = it)) },
    )
    SetCountRow(
        text = pluralStringResource(R.plurals.plans_sets_count, exercise.sets, exercise.sets),
        count = exercise.sets,
        range = 1..20,
        fewerLabel = stringResource(R.string.plans_fewer_sets),
        moreLabel = stringResource(R.string.plans_more_sets),
        onChange = { onChange(exercise.copy(sets = it)) },
    )

    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        RepRange.presets.forEach { preset ->
            GymFilterChip(
                selected = exercise.repRange == preset,
                onClick = {
                    onChange(
                        exercise.copy(
                            repMinText = preset.min.toString(),
                            repMaxText = preset.max.toString(),
                        )
                    )
                },
                label = { Text("${preset.min}–${preset.max}") },
            )
        }
    }

    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        NumberTextField(
            value = exercise.repMinText,
            label = stringResource(R.string.plans_rep_min),
            isError = exercise.repRange == null,
            modifier = Modifier.weight(1f),
            onValueChange = { onChange(exercise.copy(repMinText = it)) },
        )
        NumberTextField(
            value = exercise.repMaxText,
            label = stringResource(R.string.plans_rep_max),
            isError = exercise.repRange == null,
            modifier = Modifier.weight(1f),
            onValueChange = { onChange(exercise.copy(repMaxText = it)) },
        )
    }
    if (exercise.repRange == null) {
        Text(
            text = stringResource(R.string.plans_rep_range_error),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.error,
        )
    }

    NumberTextField(
        value = exercise.restSecondsText,
        label = stringResource(R.string.plans_rest_seconds),
        isError = false,
        modifier = Modifier.fillMaxWidth(),
        onValueChange = { onChange(exercise.copy(restSecondsText = it)) },
    )

    OutlinedTextField(
        value = exercise.note,
        onValueChange = { onChange(exercise.copy(note = it)) },
        label = { Text(stringResource(R.string.plans_note)) },
        singleLine = true,
        modifier = Modifier.fillMaxWidth(),
    )
}

@Composable
private fun SetCountRow(
    text: String,
    count: Int,
    range: IntRange,
    fewerLabel: String,
    moreLabel: String,
    onChange: (Int) -> Unit,
) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(
            text = text,
            style = MaterialTheme.typography.bodyMedium,
            modifier = Modifier.weight(1f),
        )
        FilledTonalIconButton(enabled = count > range.first, onClick = { onChange(count - 1) }) {
            Icon(Icons.Filled.Remove, contentDescription = fewerLabel)
        }
        Spacer(Modifier.width(8.dp))
        FilledTonalIconButton(enabled = count < range.last, onClick = { onChange(count + 1) }) {
            Icon(Icons.Filled.Add, contentDescription = moreLabel)
        }
    }
}

@Composable
private fun NumberTextField(
    value: String,
    label: String,
    isError: Boolean,
    modifier: Modifier,
    onValueChange: (String) -> Unit,
) {
    OutlinedTextField(
        value = value,
        onValueChange = { raw -> onValueChange(raw.filter { it.isDigit() }.take(4)) },
        label = { Text(label) },
        isError = isError,
        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
        singleLine = true,
        modifier = modifier,
    )
}

/** Stands between two exercises of a day and links or separates exactly these two. */
@Composable
private fun SupersetLink(isLinked: Boolean, onToggle: () -> Unit) {
    if (isLinked) {
        Box(
            modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp),
            contentAlignment = Alignment.Center,
        ) {
            FilledTonalButton(onClick = onToggle) {
                Icon(Icons.Filled.LinkOff, contentDescription = null)
                Spacer(Modifier.width(6.dp))
                Text(stringResource(R.string.plans_superset_split))
            }
        }
    } else {
        Row(
            modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            HorizontalDivider(
                modifier = Modifier.weight(1f),
                color = MaterialTheme.colorScheme.outlineVariant,
            )
            TextButton(onClick = onToggle) {
                Icon(Icons.Filled.Link, contentDescription = null)
                Spacer(Modifier.width(6.dp))
                Text(stringResource(R.string.plans_superset_with_next))
            }
            HorizontalDivider(
                modifier = Modifier.weight(1f),
                color = MaterialTheme.colorScheme.outlineVariant,
            )
        }
    }
}
