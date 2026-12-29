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
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.search.ExerciseFilter
import at.leonhorner.justanothergymapp.core.search.ExerciseSearch
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.filter
import java.util.UUID

/**
 * Searchable list of all exercises. An unknown name can be created directly from the search.
 *
 * @param gymId The gym to offer as a filter.
 * @param substituted The exercise that is replaced. It is not offered itself, and its muscles are
 *   the first filter.
 */
@Composable
fun ExercisePickerSheet(
    snapshot: GymDataSnapshot,
    gymId: UUID?,
    onPick: (Exercise) -> Unit,
    onCreateNew: (String) -> Unit,
    onDismiss: () -> Unit,
    substituted: Exercise? = null,
) {
    val isGerman = AppFormatting.isGermanLocale()
    val exercises = snapshot.exercises
    var query by remember { mutableStateOf("") }
    var filter by remember {
        mutableStateOf(substituted?.let(ExerciseFilter::substituteFor) ?: ExerciseFilter())
    }
    val name = query.trim()
    val filtered =
        remember(snapshot, name, filter, isGerman) {
            ExerciseSearch.filter(
                exercises,
                name,
                isGerman,
                variants = snapshot.variants,
                filter = filter,
                excludedId = substituted?.id,
            )
        }
    val canCreate = name.isNotEmpty() && exercises.none { it.name.equals(name, ignoreCase = true) }
    val title =
        stringResource(
            if (substituted == null) R.string.plans_add_exercise
            else R.string.workout_substitute_title
        )

    GymFullScreenSheet(title = title, onDismiss = onDismiss) { innerPadding ->
        Column(modifier = Modifier.fillMaxSize().padding(innerPadding)) {
            GymSearchField(
                query,
                onValueChange = { query = it },
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
            )
            if (exercises.isNotEmpty()) {
                ExerciseFilterBar(
                    filter = filter,
                    onFilterChange = { filter = it },
                    snapshot = snapshot,
                    gym = snapshot.gyms.firstOrNull { it.id == gymId },
                    substituted = substituted,
                )
            }
            LazyColumn(
                modifier = Modifier.weight(1f),
                contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 16.dp),
            ) {
                if (canCreate) {
                    item {
                        Button(
                            onClick = { onCreateNew(name) },
                            modifier =
                                Modifier.fillMaxWidth()
                                    .padding(top = 8.dp, bottom = 12.dp)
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
                if (filtered.isNotEmpty() || filter.isActive) {
                    item {
                        ExerciseResultHeader(
                            count = filtered.size,
                            filter = filter,
                            onClear = { filter = ExerciseFilter() },
                        )
                    }
                }
                if (filtered.isEmpty() && filter.isActive) {
                    item { NoFilteredExerciseCard(onClear = { filter = ExerciseFilter() }) }
                }
                items(filtered, key = { it.id }) { exercise ->
                    GymSectionCard(
                        modifier = Modifier.padding(bottom = 8.dp),
                        contentPadding = PaddingValues(0.dp),
                    ) {
                        GymListRow(
                            title = exercise.name,
                            subtitle =
                                AppFormatting.exerciseDetails(
                                    exercise,
                                    snapshot.variants,
                                    isGerman,
                                ),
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
