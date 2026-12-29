package at.leonhorner.justanothergymapp.ui.components

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.FitnessCenter
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.search.ExerciseSearch
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.filter

/** Searchable list of all exercises. An unknown name can be created directly from the search. */
@Composable
fun ExercisePickerSheet(
    exercises: List<Exercise>,
    onPick: (Exercise) -> Unit,
    onCreateNew: (String) -> Unit,
    onDismiss: () -> Unit,
    title: String = stringResource(R.string.plans_add_exercise),
) {
    val isGerman = AppFormatting.isGermanLocale()
    var query by remember { mutableStateOf("") }
    val name = query.trim()
    val filtered = remember(exercises, name) { ExerciseSearch.filter(exercises, name, isGerman) }
    val canCreate = name.isNotEmpty() && exercises.none { it.name.equals(name, ignoreCase = true) }

    GymFullScreenSheet(title = title, onDismiss = onDismiss) { innerPadding ->
        Column(modifier = Modifier.fillMaxSize().padding(innerPadding)) {
            GymSearchField(
                query,
                onValueChange = { query = it },
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
            )
            LazyColumn(modifier = Modifier.weight(1f), contentPadding = PaddingValues(16.dp)) {
                if (canCreate) {
                    item {
                        Button(
                            onClick = { onCreateNew(name) },
                            modifier =
                                Modifier.fillMaxWidth()
                                    .padding(bottom = 12.dp)
                                    .heightIn(min = 48.dp),
                        ) {
                            Icon(Icons.Filled.Add, contentDescription = null)
                            Spacer(Modifier.width(6.dp))
                            Text(stringResource(R.string.plans_create_exercise_named, name))
                        }
                    }
                }
                if (exercises.isEmpty() && name.isEmpty()) {
                    item {
                        GymEmptyStateCard(
                            icon = Icons.Filled.FitnessCenter,
                            title = stringResource(R.string.exercises_empty_title),
                            subtitle = stringResource(R.string.picker_empty_subtitle),
                        )
                    }
                }
                items(filtered, key = { it.id }) { exercise ->
                    GymSectionCard(
                        modifier = Modifier.padding(bottom = 8.dp),
                        contentPadding = PaddingValues(0.dp),
                    ) {
                        GymListRow(
                            title = exercise.name,
                            subtitle =
                                exercise.primaryMuscles.joinToString(", ") {
                                    AppFormatting.localizedMuscle(it, isGerman)
                                },
                            onClick = { onPick(exercise) },
                            trailing = {
                                Icon(
                                    Icons.Filled.Add,
                                    contentDescription = null,
                                    tint = MaterialTheme.colorScheme.primary,
                                )
                            },
                        )
                    }
                }
            }
        }
    }
}
