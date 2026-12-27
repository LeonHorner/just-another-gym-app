package at.leonhorner.justanothergymapp.ui.settings

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.SearchOff
import androidx.compose.material3.Checkbox
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Gym
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.VariantOption
import at.leonhorner.justanothergymapp.data.search
import at.leonhorner.justanothergymapp.data.variantOptions
import at.leonhorner.justanothergymapp.ui.components.GymEmptyStateCard
import at.leonhorner.justanothergymapp.ui.components.GymFullScreenSheet
import at.leonhorner.justanothergymapp.ui.components.GymSearchField

/** Checklist of the machines a gym has. Every tap is saved at once. */
@Composable
fun GymVariantsSheet(store: GymStore, gym: Gym, onDismiss: () -> Unit) {
    val state by store.state.collectAsState()
    val isGerman = AppFormatting.isGermanLocale()
    var query by remember { mutableStateOf("") }
    val variants =
        state.snapshot.variants.filter { it.gymAvailability == GymAvailability.selectedGyms }
    // Variants with a gym or a name are machines the user knows. The others come with the library.
    // Fixed while the sheet is open, so that a row does not jump when it is tapped.
    val knownIds = remember {
        variants.filter { it.gymIds.isNotEmpty() || it.name != null }.map { it.id }.toSet()
    }
    val options = state.snapshot.variantOptions(variants, isGerman).search(query)
    val (known, others) = options.partition { it.id in knownIds }
    val variantById = variants.associateBy { it.id }

    @Composable
    fun MachineRow(option: VariantOption, variant: Variant) {
        val isHere = gym.id in variant.gymIds
        val otherGyms =
            state.snapshot.gyms
                .filter { it.id != gym.id && it.id in variant.gymIds }
                .joinToString(", ") { it.name }
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            modifier =
                Modifier.fillMaxWidth()
                    .toggleable(value = isHere, role = Role.Checkbox) {
                        if (it) store.adoptVariant(variant.id, gym.id)
                        else store.removeVariantFromGym(variant.id, gym.id)
                    }
                    .heightIn(min = 56.dp)
                    .padding(vertical = 6.dp),
        ) {
            Checkbox(checked = isHere, onCheckedChange = null)
            Column(modifier = Modifier.weight(1f)) {
                Text(option.exerciseName, fontWeight = FontWeight.Medium)
                Text(
                    option.equipment,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                if (otherGyms.isNotEmpty()) {
                    Text(
                        stringResource(R.string.gyms_also_at, otherGyms),
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
        }
    }

    fun LazyListScope.machines(titleId: Int, machines: List<VariantOption>) {
        if (machines.isEmpty()) return
        item {
            Text(
                stringResource(titleId),
                style = MaterialTheme.typography.titleSmall,
                modifier = Modifier.padding(vertical = 8.dp).semantics { heading() },
            )
        }
        items(machines, key = { it.id }) { option ->
            variantById[option.id]?.let { MachineRow(option, it) }
        }
    }

    GymFullScreenSheet(
        title = stringResource(R.string.gyms_choose_machines),
        onDismiss = onDismiss,
    ) { innerPadding ->
        Column(modifier = Modifier.fillMaxSize().padding(innerPadding)) {
            GymSearchField(
                query,
                onValueChange = { query = it },
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
            )
            LazyColumn(modifier = Modifier.weight(1f), contentPadding = PaddingValues(16.dp)) {
                if (options.isEmpty()) {
                    item {
                        GymEmptyStateCard(
                            icon = Icons.Filled.SearchOff,
                            title = stringResource(R.string.common_no_matches),
                            subtitle = stringResource(R.string.picker_variants_no_matches),
                        )
                    }
                }
                machines(R.string.gyms_known_machines, known)
                machines(R.string.gyms_library_machines, others)
            }
        }
    }
}
