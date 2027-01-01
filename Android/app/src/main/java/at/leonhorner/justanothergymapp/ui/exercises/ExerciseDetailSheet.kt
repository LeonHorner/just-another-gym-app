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
import androidx.compose.material.icons.automirrored.filled.CallMerge
import androidx.compose.material.icons.automirrored.filled.OpenInNew
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Tune
import androidx.compose.material3.Button
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.ReferenceVideoLink
import at.leonhorner.justanothergymapp.core.model.RestDuration
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.mergeCandidates
import at.leonhorner.justanothergymapp.core.model.weightUnitForVariant
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.MuscleCatalog
import at.leonhorner.justanothergymapp.ui.components.GymConfirmDialog
import at.leonhorner.justanothergymapp.ui.components.GymFilterChip
import at.leonhorner.justanothergymapp.ui.components.GymFullScreenSheet
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymSectionTitle
import at.leonhorner.justanothergymapp.ui.components.GymTagPill
import at.leonhorner.justanothergymapp.ui.components.RestChoice

@OptIn(ExperimentalLayoutApi::class)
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
    var secondaryMuscles by
        remember(exercise.id) { mutableStateOf(exercise.secondaryMuscles.toSet()) }

    var defaultRest by remember(exercise.id) { mutableStateOf(exercise.defaultRestSeconds) }

    var editingVariant by remember { mutableStateOf<Variant?>(null) }
    var showCreateVariant by remember { mutableStateOf(false) }
    var showMerge by remember { mutableStateOf(false) }
    var showDeleteExerciseDialog by remember { mutableStateOf(false) }
    var variantToDelete by remember { mutableStateOf<Variant?>(null) }

    val variants = state.snapshot.variants.filter { it.exerciseId == exercise.id }
    val mainImages = rememberMainImages(store)
    val muscles = MuscleCatalog.including(exercise.primaryMuscles + exercise.secondaryMuscles)

    val hasUnsavedChanges =
        name != exercise.name ||
            description != exercise.description ||
            defaultRest != exercise.defaultRestSeconds ||
            primaryMuscles != exercise.primaryMuscles.toSet() ||
            secondaryMuscles != exercise.secondaryMuscles.toSet()

    GymFullScreenSheet(
        title = exercise.name,
        onDismiss = onDismiss,
        hasUnsavedChanges = hasUnsavedChanges,
        actions = {
            IconButton(onClick = { showDeleteExerciseDialog = true }) {
                Icon(
                    Icons.Filled.Delete,
                    contentDescription = stringResource(R.string.common_delete),
                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            TextButton(
                enabled = name.trim().isNotEmpty(),
                onClick = {
                    store.saveExercise(
                        exercise.copy(
                            name = name.trim(),
                            description = description.trim(),
                            defaultRestSeconds = defaultRest,
                            primaryMuscles = primaryMuscles.toList(),
                            secondaryMuscles = secondaryMuscles.filter { it !in primaryMuscles },
                        )
                    )
                    onDismiss()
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
            if (variants.any { it.id in mainImages }) {
                item {
                    MainImageBanner(
                        store.mediaStorage,
                        variants.mapNotNull { variant ->
                            mainImages[variant.id]?.let {
                                val name = AppFormatting.variantName(variant, isGerman)
                                val gyms = state.snapshot.availabilityName(variant)
                                MainImageBannerItem(variant.id, "$name · $gyms", it)
                            }
                        },
                    )
                }
            }

            if (primaryMuscles.isNotEmpty() || secondaryMuscles.isNotEmpty()) {
                item {
                    GymSectionCard(header = stringResource(R.string.exercises_muscles)) {
                        TrainedMuscles(primaryMuscles, secondaryMuscles)
                    }
                }
            }

            item { ExerciseHistoryCard(store, exercise.id, variants) }

            item {
                GymSectionTitle(stringResource(R.string.exercises_variants_header)) {
                    TextButton(onClick = { showCreateVariant = true }) {
                        Icon(Icons.Filled.Add, contentDescription = null)
                        Spacer(Modifier.width(4.dp))
                        Text(stringResource(R.string.variants_add))
                    }
                }
            }

            items(variants, key = { it.id }) { variant ->
                val availabilityLabel = state.snapshot.availabilityName(variant)
                val mediaFiles = remember(state, variant.id) { store.mediaFilesOf(variant.id) }
                GymSectionCard {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        mainImages[variant.id]?.let {
                            MainImageThumbnail(store.mediaStorage, it)
                            Spacer(Modifier.width(12.dp))
                        }
                        Text(
                            text = AppFormatting.variantName(variant, isGerman),
                            style =
                                MaterialTheme.typography.titleMedium.copy(
                                    fontWeight = FontWeight.SemiBold
                                ),
                            modifier = Modifier.weight(1f),
                        )
                        GymTagPill(text = availabilityLabel)
                    }
                    Spacer(Modifier.height(4.dp))
                    Text(
                        text =
                            listOfNotNull(
                                    variant.name?.let {
                                        AppFormatting.localizedEquipment(
                                            variant.equipment,
                                            isGerman,
                                        )
                                    },
                                    AppFormatting.weightKindLabel(variant.weightKind, isGerman),
                                )
                                .joinToString(" · "),
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    variant.normalizedBaseWeight?.let { base ->
                        Text(
                            text =
                                stringResource(
                                    R.string.variants_base_weight_summary,
                                    AppFormatting.formatWeight(
                                        base,
                                        unit = state.snapshot.weightUnitForVariant(variant),
                                    ),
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
                    if (mediaFiles.isNotEmpty()) {
                        Spacer(Modifier.height(8.dp))
                        VariantMediaStrip(store.mediaStorage, mediaFiles)
                    }
                    // Only a web address is opened, and its host shows where the link leads.
                    val videoLink = ReferenceVideoLink.url(variant.externalVideoURL)
                    videoLink?.let(ReferenceVideoLink::host)?.let { host ->
                        Text(
                            text = stringResource(R.string.variants_video_host, host),
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                    Spacer(Modifier.height(8.dp))
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        FilledTonalButton(onClick = { editingVariant = variant }) {
                            Icon(Icons.Filled.Edit, contentDescription = null)
                            Spacer(Modifier.width(4.dp))
                            Text(stringResource(R.string.common_edit))
                        }
                        if (videoLink != null) {
                            FilledTonalButton(
                                onClick = {
                                    val intent = Intent(Intent.ACTION_VIEW, Uri.parse(videoLink))
                                    runCatching { context.startActivity(intent) }
                                }
                            ) {
                                Icon(Icons.AutoMirrored.Filled.OpenInNew, contentDescription = null)
                                Spacer(Modifier.width(4.dp))
                                Text(stringResource(R.string.variants_open_video))
                            }
                        }
                        Spacer(Modifier.weight(1f))
                        IconButton(onClick = { variantToDelete = variant }) {
                            Icon(
                                Icons.Filled.Delete,
                                contentDescription = stringResource(R.string.common_delete),
                                tint = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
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

            if (state.snapshot.mergeCandidates(exercise.id).size > 1) {
                item {
                    TextButton(onClick = { showMerge = true }) {
                        Icon(Icons.AutoMirrored.Filled.CallMerge, contentDescription = null)
                        Spacer(Modifier.width(6.dp))
                        Text(stringResource(R.string.merge_open))
                    }
                }
            }

            if (variants.isNotEmpty()) {
                item {
                    ExerciseInstructionsCard(store, variants, onEdit = { editingVariant = it })
                }
            }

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
                GymSectionCard(header = stringResource(R.string.exercises_default_rest)) {
                    RestChoice(
                        inheritedLabel =
                            stringResource(R.string.rest_app, RestDuration.APP_DEFAULT_SECONDS),
                        inheritedSeconds = RestDuration.APP_DEFAULT_SECONDS,
                        seconds = defaultRest,
                        onChange = { defaultRest = it },
                    )
                    Text(
                        text = stringResource(R.string.exercises_default_rest_hint),
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }

            item {
                GymSectionCard(header = stringResource(R.string.exercises_primary_muscles)) {
                    FlowRow(
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        verticalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        muscles.forEach { muscle ->
                            val selected = muscle in primaryMuscles
                            GymFilterChip(
                                selected = selected,
                                onClick = {
                                    primaryMuscles =
                                        if (selected) primaryMuscles - muscle
                                        else primaryMuscles + muscle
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
                        muscles
                            .filter { it !in primaryMuscles }
                            .forEach { muscle ->
                                val selected = muscle in secondaryMuscles
                                GymFilterChip(
                                    selected = selected,
                                    onClick = {
                                        secondaryMuscles =
                                            if (selected) secondaryMuscles - muscle
                                            else secondaryMuscles + muscle
                                    },
                                    label = {
                                        Text(AppFormatting.localizedMuscle(muscle, isGerman))
                                    },
                                )
                            }
                    }
                }
            }
        }
    }

    if (showMerge) {
        MergeVariantsSheet(store, exercise.id, onDismiss = { showMerge = false })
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
            title =
                stringResource(
                    R.string.variants_delete_title,
                    AppFormatting.variantName(variant, isGerman),
                ),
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
