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
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Link
import androidx.compose.material.icons.filled.LinkOff
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.FilledTonalIconButton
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
import androidx.compose.runtime.mutableStateSetOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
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
import at.leonhorner.justanothergymapp.core.model.defaultRestSecondsOf
import at.leonhorner.justanothergymapp.core.model.isLinkedToNext
import at.leonhorner.justanothergymapp.core.model.supersetLabels
import at.leonhorner.justanothergymapp.core.statistics.plannedMuscles
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.PlanDraft
import at.leonhorner.justanothergymapp.ui.components.ExercisePickerSheet
import at.leonhorner.justanothergymapp.ui.components.GymExpandableRow
import at.leonhorner.justanothergymapp.ui.components.GymFilterChip
import at.leonhorner.justanothergymapp.ui.components.GymFullScreenSheet
import at.leonhorner.justanothergymapp.ui.components.GymListRow
import at.leonhorner.justanothergymapp.ui.components.GymOutlinedButton
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymSectionDivider
import at.leonhorner.justanothergymapp.ui.components.GymSectionTitle
import at.leonhorner.justanothergymapp.ui.components.RestChoice
import at.leonhorner.justanothergymapp.ui.components.UndoBanner
import java.util.UUID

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
    var isAddingDay by remember { mutableStateOf(false) }
    var dayToRename by remember { mutableStateOf<PlanDraft.Day?>(null) }
    // Any number of days and exercises can be open at the same time.
    var areDetailsOpen by remember { mutableStateOf(existingPlan == null) }
    val openDays = remember {
        mutableStateSetOf<UUID>().apply { initial.days.singleOrNull()?.let { add(it.id) } }
    }
    var musclesPage by remember { mutableStateOf<PlanMusclesPage?>(null) }
    // Follow the draft, so that gaps show before the plan is saved.
    val muscleDays = remember(draft.days) { draft.daysForMuscles() }
    val openExercises = remember { mutableStateSetOf<ExerciseKey>() }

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
            item(key = "details") {
                GymSectionCard(contentPadding = PaddingValues(0.dp)) {
                    GymExpandableRow(
                        title = draft.name.ifBlank { stringResource(R.string.plans_details) },
                        summary =
                            stringResource(
                                if (existingPlan == null) R.string.plans_details_summary_new
                                else R.string.plans_details_summary
                            ),
                        isExpanded = areDetailsOpen,
                        onToggle = { areDetailsOpen = !areDetailsOpen },
                    )
                    if (areDetailsOpen) {
                        PlanDetailsFields(draft, hasReason = existingPlan != null) { draft = it }
                    }
                }
            }

            val planMuscles = muscleDays.plannedMuscles(state.snapshot.exercises)
            if (planMuscles.isNotEmpty()) {
                item(key = "muscles") {
                    GymSectionCard(contentPadding = PaddingValues(0.dp)) {
                        PlanMusclesRow(
                            muscles = planMuscles,
                            summary = planMusclesSummary(planMuscles),
                            onClick = { musclesPage = PlanMusclesPage(muscleDays, dayId = null) },
                        )
                    }
                }
            }

            item(key = "days") {
                GymSectionTitle(stringResource(R.string.plans_training_days)) {
                    TextButton(onClick = { isAddingDay = true }) {
                        Icon(Icons.Filled.Add, contentDescription = null)
                        Spacer(Modifier.width(6.dp))
                        Text(stringResource(R.string.plans_add_day))
                    }
                }
            }

            itemsIndexed(draft.days, key = { _, day -> day.id }) { dayIndex, day ->
                // A field with an error must stay visible, because it blocks saving.
                val hasError = day.exercises.any { it.repRange == null }
                val isExpanded = day.id in openDays || hasError
                GymSectionCard(contentPadding = PaddingValues(0.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        GymExpandableRow(
                            title = day.name,
                            summary =
                                daySummary(day.exercises.size, day.exercises.sumOf { it.sets }),
                            isExpanded = isExpanded,
                            onToggle = { openDays.toggle(day.id) },
                            modifier = Modifier.weight(1f),
                            isHeading = true,
                        )
                        MoveAndRemoveMenu(
                            name = day.name,
                            index = dayIndex,
                            count = draft.days.size,
                            canRemove = draft.days.size > 1,
                            onRename = { dayToRename = day },
                            onMove = { draft = draft.moveDay(dayIndex, it) },
                            onRemove = {
                                remove(R.string.plans_day_removed, draft.removeDay(dayIndex))
                            },
                        )
                    }
                    if (!isExpanded) return@GymSectionCard

                    val dayMuscles = muscleDays[dayIndex].plannedMuscles(state.snapshot.exercises)
                    if (dayMuscles.isNotEmpty()) {
                        GymSectionDivider(inset = 16.dp, verticalPadding = 0.dp)
                        PlanMusclesRow(
                            muscles = dayMuscles,
                            summary = dayMusclesSummary(dayMuscles),
                            onClick = { musclesPage = PlanMusclesPage(muscleDays, day.id) },
                            modifier = Modifier.padding(start = 12.dp),
                        )
                    }

                    val labels = day.exercises.supersetLabels()
                    day.exercises.forEachIndexed { exerciseIndex, exercise ->
                        val name =
                            state.snapshot.exercises
                                .firstOrNull { it.id == exercise.exerciseId }
                                ?.name ?: "—"
                        val defaultRest =
                            state.snapshot.exercises.defaultRestSecondsOf(exercise.exerciseId)
                        val key = exerciseKey(day, exerciseIndex)
                        val isExerciseOpen = key in openExercises || exercise.repRange == null
                        GymSectionDivider(inset = 16.dp, verticalPadding = 0.dp)
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            GymExpandableRow(
                                title = "${labels[exerciseIndex]}. $name",
                                summary =
                                    planExerciseSummary(
                                        exercise.sets,
                                        exercise.repRange?.let(AppFormatting::formatRepRange)
                                            ?: "—",
                                        exercise.restSeconds ?: defaultRest,
                                        exercise.warmUpSets,
                                    ),
                                isExpanded = isExerciseOpen,
                                onToggle = { openExercises.toggle(key) },
                                modifier = Modifier.weight(1f).padding(start = 12.dp),
                                titleStyle = MaterialTheme.typography.titleSmall,
                                accessory = {
                                    if (labels[exerciseIndex].last().isLetter()) SupersetIcon()
                                },
                            )
                            MoveAndRemoveMenu(
                                name = name,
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
                        if (isExerciseOpen) {
                            Column(
                                modifier =
                                    Modifier.padding(start = 28.dp, end = 16.dp, bottom = 12.dp),
                                verticalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                PlanExerciseFields(exercise, defaultRest) { changed ->
                                    draft =
                                        draft.updateExercise(dayIndex, exerciseIndex) { changed }
                                }
                                if (exerciseIndex < day.exercises.lastIndex) {
                                    SupersetLinkButton(
                                        day.exercises.isLinkedToNext(exerciseIndex)
                                    ) {
                                        draft =
                                            draft.toggleSupersetWithNext(dayIndex, exerciseIndex)
                                    }
                                }
                            }
                        }
                    }

                    GymSectionDivider(inset = 16.dp, verticalPadding = 0.dp)
                    GymListRow(
                        title = stringResource(R.string.plans_add_exercise),
                        titleColor = MaterialTheme.colorScheme.primary,
                        onClick = { pickExerciseForDayIndex = dayIndex },
                        leading = {
                            Icon(
                                Icons.Filled.Add,
                                contentDescription = null,
                                tint = MaterialTheme.colorScheme.primary,
                            )
                        },
                        trailing = {},
                        modifier = Modifier.padding(start = 12.dp),
                    )
                }
            }
        }
    }

    musclesPage?.let { page ->
        PlanMusclesSheet(page, state.snapshot.exercises, onDismiss = { musclesPage = null })
    }

    if (isAddingDay) {
        DayNameDialog(
            title = stringResource(R.string.plans_add_day),
            initialName = stringResource(R.string.plans_day_header, draft.days.size + 1),
            confirmLabel = stringResource(R.string.common_add),
            onConfirm = { name ->
                val day = PlanDraft.Day(name = name)
                draft = draft.copy(days = draft.days + day)
                openDays += day.id
                isAddingDay = false
            },
            onDismiss = { isAddingDay = false },
        )
    }

    dayToRename?.let { day ->
        DayNameDialog(
            title = stringResource(R.string.plans_rename_day),
            initialName = day.name,
            confirmLabel = stringResource(R.string.plans_rename),
            onConfirm = { name ->
                val index = draft.days.indexOfFirst { it.id == day.id }
                draft = draft.updateDay(index) { it.copy(name = name) }
                dayToRename = null
            },
            onDismiss = { dayToRename = null },
        )
    }

    pickExerciseForDayIndex?.let { dayIndex ->
        fun add(exercise: Exercise) {
            draft =
                draft.updateDay(dayIndex) {
                    it.copy(exercises = it.exercises + PlanDraft.Exercise(exerciseId = exercise.id))
                }
            // A new exercise usually needs its sets and repetitions adjusted.
            val day = draft.days[dayIndex]
            openExercises += exerciseKey(day, day.exercises.lastIndex)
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

/**
 * An exercise of a day in the editor. Its position would change when exercises are moved, so
 * exercises that are on the day more than once are told apart by their order.
 */
private data class ExerciseKey(val dayId: UUID, val exerciseId: UUID, val occurrence: Int)

private fun exerciseKey(day: PlanDraft.Day, index: Int): ExerciseKey {
    val id = day.exercises[index].exerciseId
    return ExerciseKey(day.id, id, day.exercises.take(index).count { it.exerciseId == id })
}

private fun <T> MutableSet<T>.toggle(item: T) {
    if (!remove(item)) add(item)
}

@Composable
private fun PlanDetailsFields(
    draft: PlanDraft,
    hasReason: Boolean,
    onChange: (PlanDraft) -> Unit,
) {
    Column(
        modifier = Modifier.padding(start = 16.dp, end = 16.dp, bottom = 16.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        OutlinedTextField(
            value = draft.name,
            onValueChange = { onChange(draft.copy(name = it)) },
            label = { Text(stringResource(R.string.plans_name_label)) },
            singleLine = true,
            modifier = Modifier.fillMaxWidth(),
        )
        DurationSelector(draft.durationCycles) { onChange(draft.copy(durationCycles = it)) }
        if (hasReason) {
            OutlinedTextField(
                value = draft.reason,
                onValueChange = { onChange(draft.copy(reason = it)) },
                label = { Text(stringResource(R.string.plans_reason_label)) },
                singleLine = true,
                modifier = Modifier.fillMaxWidth(),
            )
        }
    }
}

@Composable
private fun DayNameDialog(
    title: String,
    initialName: String,
    confirmLabel: String,
    onConfirm: (String) -> Unit,
    onDismiss: () -> Unit,
) {
    var name by remember { mutableStateOf(initialName) }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = {
            OutlinedTextField(
                value = name,
                onValueChange = { name = it },
                label = { Text(stringResource(R.string.plans_day_name_label)) },
                singleLine = true,
                modifier = Modifier.fillMaxWidth(),
            )
        },
        confirmButton = {
            Button(enabled = name.isNotBlank(), onClick = { onConfirm(name.trim()) }) {
                Text(confirmLabel)
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text(stringResource(R.string.common_cancel)) }
        },
    )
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

/** Actions of the day or exercise called [name]. [onRename] is only offered for days. */
@Composable
private fun MoveAndRemoveMenu(
    name: String,
    index: Int,
    count: Int,
    canRemove: Boolean,
    onMove: (Int) -> Unit,
    onRemove: () -> Unit,
    onRename: (() -> Unit)? = null,
) {
    var isOpen by remember { mutableStateOf(false) }

    @Composable
    fun item(label: Int, icon: ImageVector, onClick: () -> Unit) =
        DropdownMenuItem(
            text = { Text(stringResource(label)) },
            leadingIcon = { Icon(icon, contentDescription = null) },
            onClick = {
                isOpen = false
                onClick()
            },
        )

    Box {
        IconButton(onClick = { isOpen = true }) {
            Icon(
                Icons.Filled.MoreVert,
                contentDescription = stringResource(R.string.plans_actions_of, name),
            )
        }
        DropdownMenu(expanded = isOpen, onDismissRequest = { isOpen = false }) {
            if (onRename != null) item(R.string.plans_rename, Icons.Filled.Edit, onRename)
            if (index > 0) {
                item(R.string.common_move_up, Icons.Filled.ArrowUpward) { onMove(index - 1) }
            }
            if (index < count - 1) {
                item(R.string.common_move_down, Icons.Filled.ArrowDownward) { onMove(index + 1) }
            }
            if (canRemove) item(R.string.common_delete, Icons.Filled.Delete, onRemove)
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun PlanExerciseFields(
    exercise: PlanDraft.Exercise,
    defaultRest: Int,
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

    RestChoice(
        inheritedLabel = stringResource(R.string.rest_default, defaultRest),
        inheritedSeconds = defaultRest,
        seconds = exercise.restSeconds,
        onChange = { onChange(exercise.copy(restSeconds = it)) },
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

/** Links or separates exactly this exercise and the one below it. */
@Composable
private fun SupersetLinkButton(isLinked: Boolean, onToggle: () -> Unit) {
    FilledTonalButton(onClick = onToggle, modifier = Modifier.fillMaxWidth()) {
        Icon(
            if (isLinked) Icons.Filled.LinkOff else Icons.Filled.Link,
            contentDescription = null,
        )
        Spacer(Modifier.width(6.dp))
        Text(
            stringResource(
                if (isLinked) R.string.plans_superset_split else R.string.plans_superset_with_next
            )
        )
    }
}
