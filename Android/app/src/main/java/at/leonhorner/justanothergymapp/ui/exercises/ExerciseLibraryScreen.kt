package at.leonhorner.justanothergymapp.ui.exercises

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.FitnessCenter
import androidx.compose.material.icons.filled.SearchOff
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.search.ExerciseSearch
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.MuscleCatalog
import at.leonhorner.justanothergymapp.data.filter
import at.leonhorner.justanothergymapp.ui.components.GymEmptyStateCard
import at.leonhorner.justanothergymapp.ui.components.GymFilterChip
import at.leonhorner.justanothergymapp.ui.components.GymIconBadge
import at.leonhorner.justanothergymapp.ui.components.GymListRow
import at.leonhorner.justanothergymapp.ui.components.GymSearchField
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun ExerciseLibraryScreen(store: GymStore) {
    val state by store.state.collectAsState()
    val isGerman = AppFormatting.isGermanLocale()

    var query by remember { mutableStateOf("") }
    var selectedMuscle by remember { mutableStateOf<String?>(null) }
    var selectedExercise by remember { mutableStateOf<Exercise?>(null) }
    var showCreateDialog by remember { mutableStateOf(false) }
    var newExerciseName by remember { mutableStateOf("") }

    val filtered =
        remember(state.snapshot.exercises, query, selectedMuscle) {
            ExerciseSearch.filter(state.snapshot.exercises, query, isGerman).filter { ex ->
                selectedMuscle == null ||
                    selectedMuscle in ex.primaryMuscles ||
                    selectedMuscle in ex.secondaryMuscles
            }
        }

    Scaffold(
        // The surrounding screen already keeps the content clear of the system bars.
        contentWindowInsets = WindowInsets(0),
        containerColor = Color.Transparent,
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
        Column(modifier = Modifier.fillMaxSize().padding(innerPadding)) {
            GymSearchField(
                query,
                onValueChange = { query = it },
                modifier = Modifier.padding(horizontal = 16.dp),
            )

            Row(
                modifier =
                    Modifier.fillMaxWidth()
                        .horizontalScroll(rememberScrollState())
                        .padding(horizontal = 16.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                GymFilterChip(
                    selected = selectedMuscle == null,
                    onClick = { selectedMuscle = null },
                    label = { Text(stringResource(R.string.common_all)) },
                )
                MuscleCatalog.all.forEach { muscle ->
                    GymFilterChip(
                        selected = selectedMuscle == muscle,
                        onClick = {
                            selectedMuscle = if (selectedMuscle == muscle) null else muscle
                        },
                        label = { Text(AppFormatting.localizedMuscle(muscle, isGerman)) },
                    )
                }
            }

            if (state.snapshot.exercises.isEmpty()) {
                GymEmptyStateCard(
                    icon = Icons.Filled.FitnessCenter,
                    title = stringResource(R.string.exercises_empty_title),
                    subtitle = stringResource(R.string.exercises_empty_subtitle),
                    actionLabel = stringResource(R.string.exercises_new),
                    onAction = { showCreateDialog = true },
                    modifier = Modifier.weight(1f),
                )
            } else {
                LazyColumn(
                    modifier = Modifier.weight(1f),
                    contentPadding =
                        PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 96.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    if (filtered.isEmpty()) {
                        item {
                            GymEmptyStateCard(
                                icon = Icons.Filled.SearchOff,
                                title = stringResource(R.string.common_no_matches),
                                subtitle = stringResource(R.string.exercises_no_matches_subtitle),
                                actionLabel = stringResource(R.string.exercises_new),
                                onAction = {
                                    newExerciseName = query.trim()
                                    showCreateDialog = true
                                },
                            )
                        }
                    }
                    items(filtered, key = { it.id }) { exercise ->
                        val variantCount =
                            state.snapshot.variants.count { it.exerciseId == exercise.id }
                        val muscles =
                            exercise.primaryMuscles.joinToString(", ") {
                                AppFormatting.localizedMuscle(it, isGerman)
                            }
                        val variants =
                            pluralStringResource(
                                R.plurals.exercise_variant_count,
                                variantCount,
                                variantCount,
                            )
                        GymSectionCard(contentPadding = PaddingValues(0.dp)) {
                            GymListRow(
                                title = exercise.name,
                                subtitle =
                                    listOf(muscles, variants)
                                        .filter { it.isNotEmpty() }
                                        .joinToString(" · "),
                                onClick = { selectedExercise = exercise },
                                leading = { GymIconBadge(Icons.Filled.FitnessCenter) },
                            )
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
                    }
                ) {
                    Text(stringResource(R.string.common_cancel))
                }
            },
        )
    }
}
