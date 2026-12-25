package at.leonhorner.justanothergymapp.ui.components

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.SearchOff
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.data.VariantOption
import at.leonhorner.justanothergymapp.data.search
import java.util.UUID

/** Searchable list of exercise variants, sorted by exercise. */
@Composable
fun VariantPickerSheet(
    title: String,
    options: List<VariantOption>,
    onPick: (UUID) -> Unit,
    onDismiss: () -> Unit,
    selectedId: UUID? = null,
) {
    var query by remember { mutableStateOf("") }
    val filtered = remember(options, query) { options.search(query) }

    GymFullScreenSheet(title = title, onDismiss = onDismiss) { innerPadding ->
        Column(modifier = Modifier.fillMaxSize().padding(innerPadding)) {
            GymSearchField(
                query,
                onValueChange = { query = it },
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
            )
            LazyColumn(modifier = Modifier.weight(1f), contentPadding = PaddingValues(16.dp)) {
                if (filtered.isEmpty()) {
                    item {
                        GymEmptyStateCard(
                            icon = Icons.Filled.SearchOff,
                            title = stringResource(R.string.common_no_matches),
                            subtitle = stringResource(R.string.picker_variants_no_matches),
                        )
                    }
                }
                items(filtered, key = { it.id }) { option ->
                    GymSectionCard(
                        modifier = Modifier.padding(bottom = 8.dp),
                        contentPadding = PaddingValues(0.dp),
                    ) {
                        GymListRow(
                            title = option.exerciseName,
                            subtitle = option.equipment,
                            onClick = { onPick(option.id) },
                            trailing = {
                                if (option.id == selectedId) {
                                    Icon(
                                        Icons.Filled.Check,
                                        contentDescription =
                                            stringResource(R.string.common_selected),
                                        tint = MaterialTheme.colorScheme.primary,
                                    )
                                }
                            },
                        )
                    }
                }
            }
        }
    }
}
