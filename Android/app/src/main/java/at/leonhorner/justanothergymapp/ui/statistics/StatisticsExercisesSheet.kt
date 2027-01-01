package at.leonhorner.justanothergymapp.ui.statistics

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.SearchOff
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.search.ExerciseFilter
import at.leonhorner.justanothergymapp.core.search.ExerciseSearch
import at.leonhorner.justanothergymapp.core.statistics.variantTrends
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.EquipmentCatalog
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.ui.components.ExerciseFilterBar
import at.leonhorner.justanothergymapp.ui.components.ExerciseResultHeader
import at.leonhorner.justanothergymapp.ui.components.GymEmptyStateCard
import at.leonhorner.justanothergymapp.ui.components.GymFullScreenSheet
import at.leonhorner.justanothergymapp.ui.components.GymSearchField
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.NoFilteredExerciseCard

/** Every variant with logged sets, also of former plans, with search and filters. */
@Composable
fun StatisticsExercisesSheet(
    store: GymStore,
    darkTheme: Boolean,
    onOpen: (StatisticsPage) -> Unit,
    onDismiss: () -> Unit,
) {
    val state by store.state.collectAsState()
    val snapshot = state.snapshot
    val isGerman = AppFormatting.isGermanLocale()
    var query by remember { mutableStateOf("") }
    var filter by remember { mutableStateOf(ExerciseFilter()) }

    val now = remember(state) { store.now() }
    val trends = remember(state) { state.variantTrends(now).associateBy { it.variantId } }
    val stagnatingIds = remember(state) { state.stagnatingVariants().map { it.variantId }.toSet() }
    val trained =
        remember(state) {
            val variants = snapshot.variants.filter { it.id in trends }
            val exerciseIds = variants.map { it.exerciseId }.toSet()
            snapshot.copy(
                exercises = snapshot.exercises.filter { it.id in exerciseIds },
                variants = variants,
            )
        }
    val found =
        remember(trained, query, filter, isGerman) {
            ExerciseSearch.filterVariants(
                variants = trained.variants,
                exercises = trained.exercises,
                query = query,
                filter = filter,
                localizedMuscle = { AppFormatting.localizedMuscle(it, isGerman) },
                describe = { AppFormatting.variantDescription(it, isGerman) },
                equipmentType = EquipmentCatalog::baseType,
            )
        }

    GymFullScreenSheet(
        title = stringResource(R.string.stats_all_exercises),
        onDismiss = onDismiss,
    ) { innerPadding ->
        Column(modifier = Modifier.fillMaxSize().padding(innerPadding)) {
            GymSearchField(
                query,
                onValueChange = { query = it },
                modifier = Modifier.padding(horizontal = 16.dp),
            )
            ExerciseFilterBar(
                filter = filter,
                onFilterChange = { filter = it },
                snapshot = trained,
                gym = snapshot.gyms.firstOrNull { it.id == state.lastSelectedGymId },
            )
            LazyColumn(
                modifier = Modifier.weight(1f),
                contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 24.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                if (found.isNotEmpty() || filter.isActive) {
                    item(key = "header") {
                        ExerciseResultHeader(
                            count = found.size,
                            filter = filter,
                            onClear = { filter = ExerciseFilter() },
                        )
                    }
                }
                if (found.isEmpty()) {
                    item(key = "empty") {
                        if (filter.isActive) {
                            NoFilteredExerciseCard(onClear = { filter = ExerciseFilter() })
                        } else {
                            GymEmptyStateCard(
                                icon = Icons.Filled.SearchOff,
                                title = stringResource(R.string.filter_no_matches_title),
                                subtitle = stringResource(R.string.common_no_matches),
                            )
                        }
                    }
                }
                items(found, key = { it.id }) { variant ->
                    GymSectionCard(contentPadding = PaddingValues(0.dp)) {
                        ExerciseTrendRow(
                            state = state,
                            trend = trends.getValue(variant.id),
                            isStagnating = variant.id in stagnatingIds,
                            darkTheme = darkTheme,
                            now = now,
                            onClick = { onOpen(StatisticsPage.VariantDetails(variant.id)) },
                        )
                    }
                }
                if (found.isNotEmpty()) {
                    item(key = "note") {
                        Text(
                            stringResource(R.string.stats_trend_note),
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.padding(horizontal = 4.dp),
                        )
                    }
                }
            }
        }
    }
}
