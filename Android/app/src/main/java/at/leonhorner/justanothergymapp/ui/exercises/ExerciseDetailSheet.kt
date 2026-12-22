package at.leonhorner.justanothergymapp.ui.exercises

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.layout.Arrangement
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
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.OpenInNew
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Tune
import androidx.compose.material3.Button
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
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.MuscleCatalog
import at.leonhorner.justanothergymapp.ui.components.GymConfirmDialog
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymTagPill
import at.leonhorner.justanothergymapp.ui.components.dismissesKeyboard

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun ExerciseDetailSheet(
    store: GymStore,
    exercise: Exercise,
    onDismiss: () -> Unit,
) {
    val state by store.state.collectAsState()
    val context = LocalContext.current
    val isGerman = AppFormatting.isGermanLocale()

    var name by remember(exercise.id) { mutableStateOf(exercise.name) }
    var description by remember(exercise.id) { mutableStateOf(exercise.description) }
    var primaryMuscles by remember(exercise.id) { mutableStateOf(exercise.primaryMuscles.toSet()) }
    var secondaryMuscles by remember(exercise.id) { mutableStateOf(exercise.secondaryMuscles.toSet()) }

    var editingVariant by remember { mutableStateOf<Variant?>(null) }
    var showCreateVariant by remember { mutableStateOf(false) }
    var showDeleteExerciseDialog by remember { mutableStateOf(false) }
    var variantToDelete by remember { mutableStateOf<Variant?>(null) }

    val variants = state.snapshot.variants.filter { it.exerciseId == exercise.id }
    val gymNameById = state.snapshot.gyms.associate { it.id to it.name }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Surface(
            modifier = Modifier.fillMaxSize().dismissesKeyboard(),
            color = MaterialTheme.colorScheme.background,
        ) {
            Scaffold(
                topBar = {
                    TopAppBar(
                        title = { Text(exercise.name) },
                        navigationIcon = {
                            IconButton(onClick = onDismiss) {
                                Icon(Icons.Filled.Close, contentDescription = stringResource(R.string.common_close))
                            }
                        },
                        actions = {
                            IconButton(onClick = { showDeleteExerciseDialog = true }) {
                                Icon(
                                    Icons.Filled.Delete,
                                    contentDescription = stringResource(R.string.common_delete),
                                    tint = MaterialTheme.colorScheme.error,
                                )
                            }
                            TextButton(
                                enabled = name.trim().isNotEmpty(),
                                onClick = {
                                    store.saveExercise(
                                        exercise.copy(
                                            name = name.trim(),
                                            description = description.trim(),
                                            primaryMuscles = primaryMuscles.toList(),
                                            secondaryMuscles = secondaryMuscles.filter { it !in primaryMuscles },
                                        ),
                                    )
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
                    item {
                        GymSectionCard(header = stringResource(R.string.exercises_details_header)) {
                            OutlinedTextField(
                                value = name,
                                onValueChange = { name = it },
                                label = { Text(stringResource(R.string.exercises_name_label)) },
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth(),
                            )
                            Spacer(Modifier.height(8.dp))
                            OutlinedTextField(
                                value = description,
                                onValueChange = { description = it },
                                label = { Text(stringResource(R.string.exercises_description_label)) },
                                minLines = 2,
                                modifier = Modifier.fillMaxWidth(),
                            )
                        }
                    }

                    item {
                        GymSectionCard(header = stringResource(R.string.exercises_primary_muscles)) {
                            FlowRow(
                                horizontalArrangement = Arrangement.spacedBy(6.dp),
                                verticalArrangement = Arrangement.spacedBy(4.dp),
                            ) {
                                MuscleCatalog.all.forEach { muscle ->
                                    val selected = muscle in primaryMuscles
                                    FilterChip(
                                        selected = selected,
                                        onClick = {
                                            primaryMuscles = if (selected) primaryMuscles - muscle else primaryMuscles + muscle
                                            secondaryMuscles = secondaryMuscles - muscle
                                        },
                                        label = { Text(AppFormatting.localizedMuscle(muscle, isGerman)) },
                                    )
                                }
                            }
                        }
                    }

                    item {
                        GymSectionCard(header = stringResource(R.string.exercises_secondary_muscles)) {
                            FlowRow(
                                horizontalArrangement = Arrangement.spacedBy(6.dp),
                                verticalArrangement = Arrangement.spacedBy(4.dp),
                            ) {
                                MuscleCatalog.all
                                    .filter { it !in primaryMuscles }
                                    .forEach { muscle ->
                                        val selected = muscle in secondaryMuscles
                                        FilterChip(
                                            selected = selected,
                                            onClick = {
                                                secondaryMuscles = if (selected) secondaryMuscles - muscle else secondaryMuscles + muscle
                                            },
                                            label = { Text(AppFormatting.localizedMuscle(muscle, isGerman)) },
                                        )
                                    }
                            }
                        }
                    }

                    item {
                        FlowRow(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                        ) {
                            Text(
                                text = stringResource(R.string.exercises_variants_header).uppercase(),
                                style = MaterialTheme.typography.labelMedium,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                modifier = Modifier.padding(start = 12.dp).align(Alignment.CenterVertically),
                            )
                            TextButton(onClick = { showCreateVariant = true }) {
                                Icon(Icons.Filled.Add, contentDescription = null)
                                Spacer(Modifier.width(4.dp))
                                Text(stringResource(R.string.variants_add))
                            }
                        }
                    }

                    items(variants, key = { it.id }) { variant ->
                        val availabilityLabel = when {
                            variant.gymAvailability == GymAvailability.allGyms -> stringResource(R.string.variants_all_gyms)
                            variant.gymIds.isEmpty() -> stringResource(R.string.variants_unassigned)
                            else -> variant.gymIds.mapNotNull { gymNameById[it] }.joinToString(", ").ifEmpty {
                                stringResource(R.string.variants_unassigned)
                            }
                        }
                        val localMediaCount = state.localMediaByVariant[variant.id]?.size ?: 0
                        GymSectionCard {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Text(
                                    text = AppFormatting.localizedEquipment(variant.equipment, isGerman),
                                    style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold),
                                    modifier = Modifier.weight(1f),
                                )
                                GymTagPill(text = availabilityLabel)
                            }
                            Spacer(Modifier.height(4.dp))
                            Text(
                                text = AppFormatting.weightKindLabel(variant.weightKind, isGerman),
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                            variant.normalizedBaseWeight?.let { base ->
                                Text(
                                    text = stringResource(
                                        R.string.variants_base_weight_summary,
                                        AppFormatting.formatWeight(base, unit = state.weightUnit),
                                    ),
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            }
                            if (variant.settings.isNotBlank()) {
                                Spacer(Modifier.height(4.dp))
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Icon(
                                        Icons.Filled.Tune,
                                        contentDescription = null,
                                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                    )
                                    Spacer(Modifier.width(6.dp))
                                    Text(
                                        text = variant.settings,
                                        style = MaterialTheme.typography.bodySmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    )
                                }
                            }
                            if (localMediaCount > 0) {
                                Text(
                                    text = stringResource(R.string.variants_media_count, localMediaCount),
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            }
                            store.instructions(variant)?.let { instructions ->
                                ExpandableExerciseInstructions(instructions)
                            }
                            Spacer(Modifier.height(8.dp))
                            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                OutlinedButton(onClick = { editingVariant = variant }) {
                                    Icon(Icons.Filled.Edit, contentDescription = null)
                                    Spacer(Modifier.width(4.dp))
                                    Text(stringResource(R.string.common_edit))
                                }
                                if (!variant.externalVideoURL.isNullOrBlank()) {
                                    OutlinedButton(onClick = {
                                        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(variant.externalVideoURL))
                                        runCatching { context.startActivity(intent) }
                                    }) {
                                        Icon(Icons.AutoMirrored.Filled.OpenInNew, contentDescription = null)
                                        Spacer(Modifier.width(4.dp))
                                        Text(stringResource(R.string.variants_open_video))
                                    }
                                }
                                TextButton(onClick = { variantToDelete = variant }) {
                                    Text(stringResource(R.string.common_delete), color = MaterialTheme.colorScheme.error)
                                }
                            }
                        }
                    }

                    if (variants.isEmpty()) {
                        item {
                            Button(
                                onClick = { showCreateVariant = true },
                                modifier = Modifier.fillMaxWidth(),
                            ) {
                                Icon(Icons.Filled.Add, contentDescription = null)
                                Spacer(Modifier.width(6.dp))
                                Text(stringResource(R.string.variants_add))
                            }
                        }
                    }
                }
            }
        }
    }

    if (showCreateVariant) {
        VariantEditorSheet(
            store = store,
            exerciseId = exercise.id,
            existingVariant = null,
            onDismiss = { showCreateVariant = false },
        )
    }

    editingVariant?.let { variant ->
        VariantEditorSheet(
            store = store,
            exerciseId = exercise.id,
            existingVariant = variant,
            onDismiss = { editingVariant = null },
        )
    }

    if (showDeleteExerciseDialog) {
        GymConfirmDialog(
            title = stringResource(R.string.exercises_delete_title, exercise.name),
            message = stringResource(R.string.exercises_delete_message),
            confirmLabel = stringResource(R.string.common_delete),
            cancelLabel = stringResource(R.string.common_cancel),
            onConfirm = {
                store.deleteExercise(exercise.id)
                showDeleteExerciseDialog = false
                onDismiss()
            },
            onDismiss = { showDeleteExerciseDialog = false },
        )
    }

    variantToDelete?.let { variant ->
        GymConfirmDialog(
            title = stringResource(R.string.variants_delete_title, AppFormatting.localizedEquipment(variant.equipment, isGerman)),
            message = stringResource(R.string.variants_delete_message),
            confirmLabel = stringResource(R.string.common_delete),
            cancelLabel = stringResource(R.string.common_cancel),
            onConfirm = {
                store.deleteVariant(variant.id)
                variantToDelete = null
            },
            onDismiss = { variantToDelete = null },
        )
    }
}
