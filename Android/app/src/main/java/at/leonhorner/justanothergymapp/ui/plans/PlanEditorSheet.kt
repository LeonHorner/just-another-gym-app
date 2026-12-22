package at.leonhorner.justanothergymapp.ui.plans

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.ArrowDownward
import androidx.compose.material.icons.filled.ArrowUpward
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymSectionDivider
import at.leonhorner.justanothergymapp.ui.components.dismissesKeyboard
import java.util.UUID

private data class DraftPlanExercise(
    val key: UUID = UUID.randomUUID(),
    val exerciseId: UUID,
    val sets: Int = 3,
    val repMin: Int = 8,
    val repMax: Int = 12,
    val restSecondsText: String = "90",
    val supersetText: String = "",
    val note: String = "",
)

private data class DraftTrainingDay(
    val id: UUID = UUID.randomUUID(),
    val name: String,
    val exercises: List<DraftPlanExercise> = emptyList(),
)

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun PlanEditorSheet(
    store: GymStore,
    existingPlan: Plan?,
    onDismiss: () -> Unit,
) {
    val state by store.state.collectAsState()
    var planName by remember { mutableStateOf(existingPlan?.name ?: "") }
    var versionReason by remember { mutableStateOf("") }
    val days = remember {
        mutableStateListOf<DraftTrainingDay>().apply {
            val latest = existingPlan?.latestVersion
            if (latest != null && latest.days.isNotEmpty()) {
                addAll(
                    latest.days.map { day ->
                        DraftTrainingDay(
                            id = day.id,
                            name = day.name,
                            exercises = day.exercises.map { ex ->
                                DraftPlanExercise(
                                    exerciseId = ex.exerciseId,
                                    sets = ex.sets,
                                    repMin = ex.repRange.min,
                                    repMax = ex.repRange.max,
                                    restSecondsText = ex.restSeconds?.toString() ?: "",
                                    supersetText = ex.supersetGroup?.toString() ?: "",
                                    note = ex.note ?: "",
                                )
                            },
                        )
                    },
                )
            } else {
                add(DraftTrainingDay(name = "Day 1"))
            }
        }
    }

    var pickExerciseForDayIndex by remember { mutableStateOf<Int?>(null) }

    val canSave = planName.trim().isNotEmpty() && days.any { it.name.trim().isNotEmpty() }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Surface(
            modifier = Modifier.fillMaxSize().dismissesKeyboard(),
            color = MaterialTheme.colorScheme.background,
        ) {
            Scaffold(
                topBar = {
                    TopAppBar(
                        title = {
                            Text(
                                stringResource(
                                    if (existingPlan == null) R.string.plans_new else R.string.plans_edit_title,
                                ),
                            )
                        },
                        navigationIcon = {
                            IconButton(onClick = onDismiss) {
                                Icon(Icons.Filled.Close, contentDescription = stringResource(R.string.common_cancel))
                            }
                        },
                        actions = {
                            TextButton(
                                enabled = canSave,
                                onClick = {
                                    val builtDays = days.mapNotNull { draftDay ->
                                        val trimmedDay = draftDay.name.trim()
                                        if (trimmedDay.isEmpty()) return@mapNotNull null
                                        val builtExercises = draftDay.exercises.map { ex ->
                                            val minRep = ex.repMin.coerceAtLeast(1)
                                            val maxRep = ex.repMax.coerceAtLeast(minRep)
                                            val rest = ex.restSecondsText.trim().toIntOrNull()?.takeIf { it >= 0 }
                                            val superset = ex.supersetText.trim().toIntOrNull()?.takeIf { it >= 1 }
                                            PlanExercise(
                                                exerciseId = ex.exerciseId,
                                                sets = ex.sets.coerceIn(1, 20),
                                                repRange = RepRange(min = minRep, max = maxRep),
                                                restSeconds = rest,
                                                supersetGroup = superset,
                                                note = ex.note.trim().ifEmpty { null },
                                            )
                                        }
                                        TrainingDay(id = draftDay.id, name = trimmedDay, exercises = builtExercises)
                                    }
                                    val version = PlanVersion(
                                        createdAt = store.now(),
                                        reason = versionReason.trim().ifEmpty {
                                            if (existingPlan == null) "Initial version" else "Edited plan"
                                        },
                                        days = builtDays,
                                    )
                                    if (existingPlan == null) {
                                        store.createPlan(planName.trim(), version)
                                    } else {
                                        store.appendPlanVersion(version, existingPlan.id, newName = planName.trim())
                                    }
                                    onDismiss()
                                },
                            ) {
                                Text(stringResource(R.string.common_save), fontWeight = FontWeight.SemiBold)
                            }
                        },
                    )
                },
            ) { innerPadding ->
                LazyColumn(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(innerPadding),
                    contentPadding = PaddingValues(16.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    item {
                        GymSectionCard {
                            OutlinedTextField(
                                value = planName,
                                onValueChange = { planName = it },
                                label = { Text(stringResource(R.string.plans_name_label)) },
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth(),
                            )
                            if (existingPlan != null) {
                                Spacer(Modifier.height(8.dp))
                                OutlinedTextField(
                                    value = versionReason,
                                    onValueChange = { versionReason = it },
                                    label = { Text(stringResource(R.string.plans_reason_label)) },
                                    singleLine = true,
                                    modifier = Modifier.fillMaxWidth(),
                                )
                            }
                        }
                    }

                    itemsIndexed(days, key = { _, day -> day.id }) { dayIndex, day ->
                        GymSectionCard(header = stringResource(R.string.plans_day_header, dayIndex + 1)) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                OutlinedTextField(
                                    value = day.name,
                                    onValueChange = { updated -> days[dayIndex] = day.copy(name = updated) },
                                    label = { Text(stringResource(R.string.plans_day_name_label)) },
                                    singleLine = true,
                                    modifier = Modifier.weight(1f),
                                )
                                IconButton(
                                    enabled = dayIndex > 0,
                                    onClick = {
                                        val moved = days.removeAt(dayIndex)
                                        days.add(dayIndex - 1, moved)
                                    },
                                ) {
                                    Icon(Icons.Filled.ArrowUpward, contentDescription = stringResource(R.string.common_move_up))
                                }
                                IconButton(
                                    enabled = dayIndex < days.lastIndex,
                                    onClick = {
                                        val moved = days.removeAt(dayIndex)
                                        days.add(dayIndex + 1, moved)
                                    },
                                ) {
                                    Icon(Icons.Filled.ArrowDownward, contentDescription = stringResource(R.string.common_move_down))
                                }
                                IconButton(
                                    enabled = days.size > 1,
                                    onClick = { days.removeAt(dayIndex) },
                                ) {
                                    Icon(
                                        Icons.Filled.Delete,
                                        contentDescription = stringResource(R.string.common_delete),
                                        tint = if (days.size > 1) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.outline,
                                    )
                                }
                            }

                            day.exercises.forEachIndexed { exIndex, ex ->
                                val exName = state.snapshot.exercises.firstOrNull { it.id == ex.exerciseId }?.name ?: "—"
                                GymSectionDivider()
                                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        verticalAlignment = Alignment.CenterVertically,
                                    ) {
                                        Text(
                                            text = "${exIndex + 1}. $exName",
                                            style = MaterialTheme.typography.titleSmall,
                                            modifier = Modifier.weight(1f),
                                        )
                                        IconButton(
                                            enabled = exIndex > 0,
                                            onClick = {
                                                val list = day.exercises.toMutableList()
                                                val moved = list.removeAt(exIndex)
                                                list.add(exIndex - 1, moved)
                                                days[dayIndex] = day.copy(exercises = list)
                                            },
                                        ) {
                                            Icon(Icons.Filled.ArrowUpward, contentDescription = stringResource(R.string.common_move_up))
                                        }
                                        IconButton(
                                            enabled = exIndex < day.exercises.lastIndex,
                                            onClick = {
                                                val list = day.exercises.toMutableList()
                                                val moved = list.removeAt(exIndex)
                                                list.add(exIndex + 1, moved)
                                                days[dayIndex] = day.copy(exercises = list)
                                            },
                                        ) {
                                            Icon(Icons.Filled.ArrowDownward, contentDescription = stringResource(R.string.common_move_down))
                                        }
                                        IconButton(
                                            onClick = {
                                                val list = day.exercises.toMutableList()
                                                list.removeAt(exIndex)
                                                days[dayIndex] = day.copy(exercises = list)
                                            },
                                        ) {
                                            Icon(
                                                Icons.Filled.Delete,
                                                contentDescription = stringResource(R.string.common_delete),
                                                tint = MaterialTheme.colorScheme.error,
                                            )
                                        }
                                    }

                                    // Sets stepper
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Text(
                                            text = stringResource(R.string.plans_sets_count, ex.sets),
                                            style = MaterialTheme.typography.bodyMedium,
                                            modifier = Modifier.weight(1f),
                                        )
                                        OutlinedButton(onClick = {
                                            val list = day.exercises.toMutableList()
                                            list[exIndex] = ex.copy(sets = (ex.sets - 1).coerceAtLeast(1))
                                            days[dayIndex] = day.copy(exercises = list)
                                        }) { Text("−") }
                                        Spacer(Modifier.width(8.dp))
                                        OutlinedButton(onClick = {
                                            val list = day.exercises.toMutableList()
                                            list[exIndex] = ex.copy(sets = (ex.sets + 1).coerceAtMost(20))
                                            days[dayIndex] = day.copy(exercises = list)
                                        }) { Text("+") }
                                    }

                                    // Rep range presets
                                    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                        RepRange.presets.forEach { preset ->
                                            FilterChip(
                                                selected = ex.repMin == preset.min && ex.repMax == preset.max,
                                                onClick = {
                                                    val list = day.exercises.toMutableList()
                                                    list[exIndex] = ex.copy(repMin = preset.min, repMax = preset.max)
                                                    days[dayIndex] = day.copy(exercises = list)
                                                },
                                                label = { Text("${preset.min}–${preset.max}") },
                                            )
                                        }
                                    }

                                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                        OutlinedTextField(
                                            value = ex.repMin.toString(),
                                            onValueChange = { raw ->
                                                val parsed = raw.toIntOrNull() ?: return@OutlinedTextField
                                                val list = day.exercises.toMutableList()
                                                list[exIndex] = ex.copy(repMin = parsed.coerceAtLeast(1))
                                                days[dayIndex] = day.copy(exercises = list)
                                            },
                                            label = { Text(stringResource(R.string.plans_rep_min)) },
                                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                                            singleLine = true,
                                            modifier = Modifier.weight(1f),
                                        )
                                        OutlinedTextField(
                                            value = ex.repMax.toString(),
                                            onValueChange = { raw ->
                                                val parsed = raw.toIntOrNull() ?: return@OutlinedTextField
                                                val list = day.exercises.toMutableList()
                                                list[exIndex] = ex.copy(repMax = parsed.coerceAtLeast(1))
                                                days[dayIndex] = day.copy(exercises = list)
                                            },
                                            label = { Text(stringResource(R.string.plans_rep_max)) },
                                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                                            singleLine = true,
                                            modifier = Modifier.weight(1f),
                                        )
                                    }

                                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                        OutlinedTextField(
                                            value = ex.restSecondsText,
                                            onValueChange = { raw ->
                                                val list = day.exercises.toMutableList()
                                                list[exIndex] = ex.copy(restSecondsText = raw.filter { it.isDigit() })
                                                days[dayIndex] = day.copy(exercises = list)
                                            },
                                            label = { Text(stringResource(R.string.plans_rest_seconds)) },
                                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                                            singleLine = true,
                                            modifier = Modifier.weight(1f),
                                        )
                                        OutlinedTextField(
                                            value = ex.supersetText,
                                            onValueChange = { raw ->
                                                val list = day.exercises.toMutableList()
                                                list[exIndex] = ex.copy(supersetText = raw.filter { it.isDigit() }.take(1))
                                                days[dayIndex] = day.copy(exercises = list)
                                            },
                                            label = { Text(stringResource(R.string.plans_superset_group)) },
                                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                                            singleLine = true,
                                            modifier = Modifier.weight(1f),
                                        )
                                    }

                                    OutlinedTextField(
                                        value = ex.note,
                                        onValueChange = { raw ->
                                            val list = day.exercises.toMutableList()
                                            list[exIndex] = ex.copy(note = raw)
                                            days[dayIndex] = day.copy(exercises = list)
                                        },
                                        label = { Text(stringResource(R.string.plans_note)) },
                                        singleLine = true,
                                        modifier = Modifier.fillMaxWidth(),
                                    )
                                }
                            }

                            Spacer(Modifier.height(10.dp))
                            OutlinedButton(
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
                            onClick = { days.add(DraftTrainingDay(name = "Day ${days.size + 1}")) },
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            Icon(Icons.Filled.Add, contentDescription = null)
                            Spacer(Modifier.width(6.dp))
                            Text(stringResource(R.string.plans_add_day))
                        }
                    }
                }
            }
        }
    }

    pickExerciseForDayIndex?.let { dayIndex ->
        ExerciseQuickPickerDialog(
            exercises = state.snapshot.exercises,
            onPick = { exercise ->
                val day = days[dayIndex]
                days[dayIndex] = day.copy(exercises = day.exercises + DraftPlanExercise(exerciseId = exercise.id))
                pickExerciseForDayIndex = null
            },
            onCreateNew = { name ->
                val created = store.saveExercise(Exercise(name = name.trim()))
                val day = days[dayIndex]
                days[dayIndex] = day.copy(exercises = day.exercises + DraftPlanExercise(exerciseId = created.id))
                pickExerciseForDayIndex = null
            },
            onDismiss = { pickExerciseForDayIndex = null },
        )
    }
}

@Composable
private fun ExerciseQuickPickerDialog(
    exercises: List<Exercise>,
    onPick: (Exercise) -> Unit,
    onCreateNew: (String) -> Unit,
    onDismiss: () -> Unit,
) {
    var query by remember { mutableStateOf("") }
    val filtered = remember(exercises, query) {
        val q = query.trim().lowercase()
        if (q.isEmpty()) exercises.sortedBy { it.name.lowercase() }
        else exercises.filter { it.name.lowercase().contains(q) }.sortedBy { it.name.lowercase() }
    }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.plans_add_exercise)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(
                    value = query,
                    onValueChange = { query = it },
                    label = { Text(stringResource(R.string.common_search)) },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
                if (query.trim().isNotEmpty() && filtered.none { it.name.equals(query.trim(), ignoreCase = true) }) {
                    Button(
                        onClick = { onCreateNew(query.trim()) },
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Icon(Icons.Filled.Add, contentDescription = null)
                        Spacer(Modifier.width(4.dp))
                        Text(stringResource(R.string.plans_create_exercise_named, query.trim()))
                    }
                }
                LazyColumn(modifier = Modifier.height(260.dp)) {
                    itemsIndexed(filtered, key = { _, ex -> ex.id }) { _, exercise ->
                        TextButton(
                            onClick = { onPick(exercise) },
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            Text(
                                text = exercise.name,
                                modifier = Modifier.fillMaxWidth(),
                            )
                        }
                    }
                }
            }
        },
        confirmButton = {
            TextButton(onClick = onDismiss) {
                Text(stringResource(R.string.common_close))
            }
        },
    )
}
