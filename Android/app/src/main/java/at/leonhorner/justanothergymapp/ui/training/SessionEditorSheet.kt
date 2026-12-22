package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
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
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SessionEditorSheet(
    store: GymStore,
    session: WorkoutSession,
    onDismiss: () -> Unit,
) {
    val state by store.state.collectAsState()
    val variantById = state.snapshot.variants.associateBy { it.id }
    val exerciseById = state.snapshot.exercises.associateBy { it.id }
    val editableExercises = remember(session.id) {
        mutableStateListOf<SessionExercise>().apply { addAll(session.exercises) }
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Surface(modifier = Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
            Scaffold(
                topBar = {
                    TopAppBar(
                        title = { Text(stringResource(R.string.session_edit_title)) },
                        navigationIcon = {
                            IconButton(onClick = onDismiss) {
                                Icon(Icons.Filled.Close, contentDescription = stringResource(R.string.common_cancel))
                            }
                        },
                        actions = {
                            TextButton(
                                onClick = {
                                    store.saveSession(session.copy(exercises = editableExercises.toList()))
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
                    itemsIndexed(editableExercises) { exIdx, sessionEx ->
                        val variant = variantById[sessionEx.variantId]
                        val exName = variant?.let { exerciseById[it.exerciseId]?.name } ?: "—"
                        GymSectionCard(header = exName) {
                            sessionEx.sets.forEachIndexed { setIdx, set ->
                                Row(
                                    modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                                ) {
                                    FilterChip(
                                        selected = set.type == SetType.warmUp,
                                        onClick = {
                                            val updatedSets = sessionEx.sets.toMutableList()
                                            updatedSets[setIdx] = set.copy(
                                                type = if (set.type == SetType.warmUp) SetType.working else SetType.warmUp,
                                            )
                                            editableExercises[exIdx] = sessionEx.copy(sets = updatedSets)
                                        },
                                        label = { Text(if (set.type == SetType.warmUp) "W" else "${setIdx + 1}") },
                                    )
                                    OutlinedTextField(
                                        value = set.weight?.let { AppFormatting.formatNumber(it) } ?: "",
                                        onValueChange = { raw ->
                                            val updatedSets = sessionEx.sets.toMutableList()
                                            updatedSets[setIdx] = set.copy(weight = AppFormatting.parseDecimalInput(raw))
                                            editableExercises[exIdx] = sessionEx.copy(sets = updatedSets)
                                        },
                                        label = { Text(state.weightUnit.rawValue) },
                                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                                        singleLine = true,
                                        modifier = Modifier.weight(1f),
                                    )
                                    OutlinedTextField(
                                        value = set.reps?.toString() ?: "",
                                        onValueChange = { raw ->
                                            val updatedSets = sessionEx.sets.toMutableList()
                                            updatedSets[setIdx] = set.copy(reps = raw.toIntOrNull())
                                            editableExercises[exIdx] = sessionEx.copy(sets = updatedSets)
                                        },
                                        label = { Text(stringResource(R.string.workout_reps)) },
                                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                                        singleLine = true,
                                        modifier = Modifier.weight(1f),
                                    )
                                    IconButton(onClick = {
                                        val updatedSets = sessionEx.sets.toMutableList().apply { removeAt(setIdx) }
                                        editableExercises[exIdx] = sessionEx.copy(sets = updatedSets)
                                    }) {
                                        Icon(
                                            Icons.Filled.Delete,
                                            contentDescription = stringResource(R.string.common_delete),
                                            tint = MaterialTheme.colorScheme.error,
                                        )
                                    }
                                }
                            }
                            Spacer(Modifier.height(6.dp))
                            OutlinedButton(
                                onClick = {
                                    val last = sessionEx.sets.lastOrNull()
                                    val added = WorkoutSet(type = SetType.working, weight = last?.weight, reps = last?.reps)
                                    editableExercises[exIdx] = sessionEx.copy(sets = sessionEx.sets + added)
                                },
                                modifier = Modifier.fillMaxWidth(),
                            ) {
                                Icon(Icons.Filled.Add, contentDescription = null)
                                Text(stringResource(R.string.workout_add_set))
                            }
                        }
                    }
                }
            }
        }
    }
}
