package at.leonhorner.justanothergymapp.ui.settings

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Gym
import at.leonhorner.justanothergymapp.core.model.PlateSet
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.savingPlateSet
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.PlateSetForm
import at.leonhorner.justanothergymapp.ui.components.GymFullScreenSheet
import at.leonhorner.justanothergymapp.ui.components.GymOutlinedButton
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import java.util.UUID

/** Editor for the name and the plates of one plate set of a gym. */
@Composable
fun PlateSetEditorSheet(
    store: GymStore,
    gym: Gym,
    plateSet: PlateSet?,
    unit: WeightUnit,
    onSaved: (PlateSet) -> Unit = {},
    onDismiss: () -> Unit,
) {
    val suggestedName =
        if (gym.plateSets.isEmpty()) stringResource(R.string.plates_suggested_name) else ""
    var form by remember { mutableStateOf(PlateSetForm(plateSet, suggestedName, unit)) }
    val initialForm = remember { form }
    var focusedEntryId by remember { mutableStateOf<UUID?>(null) }

    GymFullScreenSheet(
        title =
            stringResource(
                if (plateSet == null) R.string.plates_new_set else R.string.plates_edit_set
            ),
        onDismiss = onDismiss,
        hasUnsavedChanges = form != initialForm,
        closeLabel = stringResource(R.string.common_cancel),
        actions = {
            TextButton(
                enabled = form.plateSet != null,
                onClick = {
                    form.plateSet?.let { saved ->
                        store.updateGym(gym.id) { it.savingPlateSet(saved) }
                        onSaved(saved)
                        onDismiss()
                    }
                },
            ) {
                Text(stringResource(R.string.common_save), fontWeight = FontWeight.SemiBold)
            }
        },
    ) { innerPadding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize().padding(innerPadding),
            contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            item {
                GymSectionCard {
                    OutlinedTextField(
                        value = form.name,
                        onValueChange = { form = form.copy(name = it) },
                        label = { Text(stringResource(R.string.plates_name_label)) },
                        placeholder = { Text(stringResource(R.string.plates_name_placeholder)) },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
            }
            item {
                GymSectionCard(
                    header = stringResource(R.string.plates_header),
                    footer = stringResource(R.string.plates_editor_hint),
                ) {
                    form.entries.forEach { entry ->
                        key(entry.id) {
                            PlateRow(
                                entry = entry,
                                unit = unit,
                                requestsFocus = focusedEntryId == entry.id,
                                onFocused = { focusedEntryId = null },
                                onChange = { form = form.changeEntry(it) },
                                onRemove = { form = form.removeEntry(entry.id) },
                            )
                        }
                    }
                    GymOutlinedButton(
                        onClick = {
                            form = form.addEntry()
                            focusedEntryId = form.emptyEntryId
                        },
                        modifier = Modifier.fillMaxWidth().padding(top = 6.dp),
                    ) {
                        Icon(Icons.Filled.Add, contentDescription = null)
                        Spacer(Modifier.width(6.dp))
                        Text(stringResource(R.string.plates_add))
                    }
                }
            }
        }
    }
}

@Composable
private fun PlateRow(
    entry: PlateSetForm.Entry,
    unit: WeightUnit,
    requestsFocus: Boolean,
    onFocused: () -> Unit,
    onChange: (PlateSetForm.Entry) -> Unit,
    onRemove: () -> Unit,
) {
    val focusRequester = remember { FocusRequester() }
    LaunchedEffect(requestsFocus) {
        if (requestsFocus) {
            focusRequester.requestFocus()
            onFocused()
        }
    }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        OutlinedTextField(
            value = entry.weightText,
            onValueChange = { onChange(entry.copy(weightText = it)) },
            label = { Text("${stringResource(R.string.workout_weight)} (${unit.rawValue})") },
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
            singleLine = true,
            modifier = Modifier.weight(1f).focusRequester(focusRequester),
        )
        OutlinedTextField(
            value = entry.countText,
            onValueChange = { text ->
                onChange(entry.copy(countText = text.filter { it.isDigit() }.take(3)))
            },
            label = { Text(stringResource(R.string.plates_count_label)) },
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
            singleLine = true,
            modifier = Modifier.weight(1f),
        )
        IconButton(onClick = onRemove) {
            Icon(
                Icons.Filled.Delete,
                contentDescription =
                    stringResource(R.string.variants_list_remove, entry.weightText),
                tint = MaterialTheme.colorScheme.error,
            )
        }
    }
}
