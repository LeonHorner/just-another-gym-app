package at.leonhorner.justanothergymapp.ui.exercises

import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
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
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Download
import androidx.compose.material.icons.filled.FitnessCenter
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.StarterExerciseLibrary
import at.leonhorner.justanothergymapp.ui.components.GymEmptyStateCard
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymTagPill
import kotlinx.coroutines.launch

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun ExerciseLibraryScreen(store: GymStore) {
    val state by store.state.collectAsState()
    val context = LocalContext.current
    val isGerman = AppFormatting.isGermanLocale()
    val snackbarHostState = remember { SnackbarHostState() }
    val scope = rememberCoroutineScope()

    var query by remember { mutableStateOf("") }
    var selectedMuscle by remember { mutableStateOf<String?>(null) }
    var selectedExercise by remember { mutableStateOf<Exercise?>(null) }
    var showCreateDialog by remember { mutableStateOf(false) }
    var newExerciseName by remember { mutableStateOf("") }

    val filtered = remember(state.snapshot.exercises, query, selectedMuscle) {
        val q = query.trim().lowercase()
        state.snapshot.exercises
            .filter { ex ->
                val matchesQuery = q.isEmpty() || ex.name.lowercase().contains(q)
                val matchesMuscle = selectedMuscle == null ||
                    selectedMuscle in ex.primaryMuscles ||
                    selectedMuscle in ex.secondaryMuscles
                matchesQuery && matchesMuscle
            }
            .sortedBy { it.name.lowercase() }
    }

    Scaffold(
        snackbarHost = { SnackbarHost(snackbarHostState) },
        floatingActionButton = {
            FloatingActionButton(
                onClick = { showCreateDialog = true },
                containerColor = MaterialTheme.colorScheme.primary,
                contentColor = MaterialTheme.colorScheme.onPrimary,
            ) {
                Icon(Icons.Filled.Add, contentDescription = stringResource(R.string.exercises_new))
            }
        },
    ) { innerPadding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding),
        ) {
            OutlinedTextField(
                value = query,
                onValueChange = { query = it },
                leadingIcon = { Icon(Icons.Filled.Search, contentDescription = null) },
                placeholder = { Text(stringResource(R.string.common_search)) },
                singleLine = true,
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 8.dp),
            )

            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .horizontalScroll(rememberScrollState())
                    .padding(horizontal = 16.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                FilterChip(
                    selected = selectedMuscle == null,
                    onClick = { selectedMuscle = null },
                    label = { Text(stringResource(R.string.common_all)) },
                )
                StarterExerciseLibrary.allMuscles.forEach { muscle ->
                    FilterChip(
                        selected = selectedMuscle == muscle,
                        onClick = { selectedMuscle = if (selectedMuscle == muscle) null else muscle },
                        label = { Text(AppFormatting.localizedMuscle(muscle, isGerman)) },
                    )
                }
            }

            if (state.snapshot.exercises.isEmpty()) {
                GymEmptyStateCard(
                    icon = Icons.Filled.FitnessCenter,
                    title = stringResource(R.string.exercises_empty_title),
                    subtitle = stringResource(R.string.exercises_empty_subtitle),
                    actionLabel = stringResource(R.string.exercises_import_starter),
                    onAction = {
                        val added = store.importStarterExercises(isGerman)
                        scope.launch {
                            snackbarHostState.showSnackbar(context.getString(R.string.exercises_starter_added, added))
                        }
                    },
                    modifier = Modifier.weight(1f),
                )
            } else {
                LazyColumn(
                    modifier = Modifier.weight(1f),
                    contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 96.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    item {
                        OutlinedButton(
                            onClick = {
                                val added = store.importStarterExercises(isGerman)
                                scope.launch {
                                    snackbarHostState.showSnackbar(context.getString(R.string.exercises_starter_added, added))
                                }
                            },
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            Icon(Icons.Filled.Download, contentDescription = null)
                            Spacer(Modifier.width(6.dp))
                            Text(stringResource(R.string.exercises_import_starter))
                        }
                    }

                    items(filtered, key = { it.id }) { exercise ->
                        val variantCount = state.snapshot.variants.count { it.exerciseId == exercise.id }
                        GymSectionCard(
                            modifier = Modifier.clickable { selectedExercise = exercise },
                        ) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(
                                        text = exercise.name,
                                        style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold),
                                    )
                                    if (exercise.primaryMuscles.isNotEmpty()) {
                                        Spacer(Modifier.height(4.dp))
                                        FlowRow(
                                            horizontalArrangement = Arrangement.spacedBy(6.dp),
                                            verticalArrangement = Arrangement.spacedBy(4.dp),
                                        ) {
                                            exercise.primaryMuscles.forEach { muscle ->
                                                GymTagPill(
                                                    text = AppFormatting.localizedMuscle(muscle, isGerman),
                                                    containerColor = MaterialTheme.colorScheme.surfaceVariant,
                                                    contentColor = MaterialTheme.colorScheme.onSurfaceVariant,
                                                )
                                            }
                                        }
                                    }
                                }
                                GymTagPill(text = stringResource(R.string.exercises_variant_count, variantCount))
                            }
                        }
                    }
                }
            }
        }
    }

    selectedExercise?.let { current ->
        val fresh = state.snapshot.exercises.firstOrNull { it.id == current.id }
        if (fresh != null) {
            ExerciseDetailSheet(
                store = store,
                exercise = fresh,
                onDismiss = { selectedExercise = null },
            )
        } else {
            selectedExercise = null
        }
    }

    if (showCreateDialog) {
        AlertDialog(
            onDismissRequest = {
                showCreateDialog = false
                newExerciseName = ""
            },
            title = { Text(stringResource(R.string.exercises_new)) },
            text = {
                OutlinedTextField(
                    value = newExerciseName,
                    onValueChange = { newExerciseName = it },
                    label = { Text(stringResource(R.string.exercises_name_label)) },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
            },
            confirmButton = {
                Button(
                    enabled = newExerciseName.trim().isNotEmpty(),
                    onClick = {
                        val created = store.saveExercise(Exercise(name = newExerciseName.trim()))
                        newExerciseName = ""
                        showCreateDialog = false
                        selectedExercise = created
                    },
                ) {
                    Text(stringResource(R.string.common_add))
                }
            },
            dismissButton = {
                TextButton(
                    onClick = {
                        showCreateDialog = false
                        newExerciseName = ""
                    },
                ) {
                    Text(stringResource(R.string.common_cancel))
                }
            },
        )
    }
}
