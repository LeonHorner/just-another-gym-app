package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Gym
import at.leonhorner.justanothergymapp.core.model.PlateSet
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.assignedPlateSet
import at.leonhorner.justanothergymapp.core.model.assigningPlateSet
import at.leonhorner.justanothergymapp.core.model.defaultPlateSet
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.ui.components.GymFullScreenSheet
import at.leonhorner.justanothergymapp.ui.components.GymListRow
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.settings.PlateSetEditorSheet
import java.util.UUID

/** Chooses, creates or edits the plate set that a variant uses in the gym of the workout. */
@Composable
fun PlateSetPickerSheet(
    store: GymStore,
    gym: Gym,
    variantId: UUID,
    unit: WeightUnit,
    onDismiss: () -> Unit,
) {
    var editedPlateSet by remember { mutableStateOf<PlateSet?>(null) }
    var showNewPlateSet by remember { mutableStateOf(false) }
    val assigned = gym.assignedPlateSet(variantId)

    fun assign(plateSetId: UUID?) {
        store.updateGym(gym.id) { it.assigningPlateSet(plateSetId, variantId) }
        onDismiss()
    }

    GymFullScreenSheet(title = stringResource(R.string.plates_set), onDismiss = onDismiss) {
        innerPadding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize().padding(innerPadding),
            contentPadding = PaddingValues(16.dp),
        ) {
            item {
                GymSectionCard(
                    header = gym.name,
                    footer = stringResource(R.string.plates_picker_hint),
                    contentPadding = PaddingValues(0.dp),
                ) {
                    gym.defaultPlateSet?.let { default ->
                        ChoiceRow(
                            stringResource(R.string.plates_gym_default),
                            default.name,
                            isSelected = assigned == null,
                        ) {
                            assign(null)
                        }
                    }
                    gym.plateSets.forEach { plateSet ->
                        ChoiceRow(
                            title = plateSet.name,
                            subtitle = AppFormatting.formatPlateSummary(plateSet, unit),
                            isSelected = assigned?.id == plateSet.id,
                            onEdit = { editedPlateSet = plateSet },
                        ) {
                            assign(plateSet.id)
                        }
                    }
                    GymListRow(
                        title = stringResource(R.string.plates_new_set),
                        titleColor = MaterialTheme.colorScheme.primary,
                        onClick = { showNewPlateSet = true },
                        leading = {
                            Icon(
                                Icons.Filled.Add,
                                contentDescription = null,
                                tint = MaterialTheme.colorScheme.primary,
                            )
                        },
                        trailing = {},
                    )
                }
            }
        }
    }

    editedPlateSet?.let { plateSet ->
        PlateSetEditorSheet(store, gym, plateSet, unit, onDismiss = { editedPlateSet = null })
    }
    if (showNewPlateSet) {
        PlateSetEditorSheet(
            store = store,
            gym = gym,
            plateSet = null,
            unit = unit,
            onSaved = { saved -> assign(saved.id) },
            onDismiss = { showNewPlateSet = false },
        )
    }
}

@Composable
private fun ChoiceRow(
    title: String,
    subtitle: String,
    isSelected: Boolean,
    onEdit: (() -> Unit)? = null,
    onSelect: () -> Unit,
) {
    GymListRow(
        title = title,
        subtitle = subtitle,
        onClick = onSelect,
        modifier = Modifier.semantics { selected = isSelected },
        trailing = {
            if (isSelected)
                Icon(
                    Icons.Filled.Check,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.primary,
                )
            onEdit?.let {
                IconButton(onClick = it) {
                    Icon(
                        Icons.Filled.Edit,
                        contentDescription = stringResource(R.string.plates_edit_named, title),
                    )
                }
            }
        },
    )
}
