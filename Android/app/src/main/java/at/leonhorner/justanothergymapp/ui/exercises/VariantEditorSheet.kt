package at.leonhorner.justanothergymapp.ui.exercises

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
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
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AddPhotoAlternate
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material3.Checkbox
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
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.StarterExerciseLibrary
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymSegmentedSelector
import java.util.UUID

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun VariantEditorSheet(
    store: GymStore,
    exerciseId: UUID,
    existingVariant: Variant?,
    defaultGymId: UUID? = null,
    onSaved: (Variant) -> Unit = {},
    onDismiss: () -> Unit,
) {
    val state by store.state.collectAsState()
    val context = LocalContext.current
    val isGerman = AppFormatting.isGermanLocale()

    var equipment by remember { mutableStateOf(existingVariant?.equipment ?: "") }
    var availability by remember { mutableStateOf(existingVariant?.gymAvailability ?: GymAvailability.selectedGyms) }
    var selectedGymIds by remember {
        mutableStateOf(
            when {
                existingVariant != null -> existingVariant.gymIds.toSet()
                defaultGymId != null -> setOf(defaultGymId)
                else -> emptySet()
            },
        )
    }
    var weightKind by remember { mutableStateOf(existingVariant?.weightKind ?: WeightKind.absolute) }
    var baseWeightText by remember { mutableStateOf(existingVariant?.normalizedBaseWeight?.let { AppFormatting.formatNumber(it) } ?: "") }
    var stepText by remember { mutableStateOf(existingVariant?.weightStep?.let { AppFormatting.formatNumber(it) } ?: "2.5") }
    var availableWeightsText by remember {
        mutableStateOf(existingVariant?.normalizedAvailableWeights?.joinToString(", ") { AppFormatting.formatNumber(it) } ?: "")
    }
    var useDiscreteWeights by remember { mutableStateOf(!existingVariant?.normalizedAvailableWeights.isNullOrEmpty()) }
    var settings by remember { mutableStateOf(existingVariant?.settings ?: "") }
    var videoUrl by remember { mutableStateOf(existingVariant?.externalVideoURL ?: "") }
    val mediaFiles = remember {
        mutableStateListOf<String>().apply {
            existingVariant?.id?.let { id -> addAll(state.localMediaByVariant[id].orEmpty()) }
        }
    }

    val mediaPicker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri: Uri? ->
        if (uri != null) {
            runCatching {
                val bytes = context.contentResolver.openInputStream(uri)?.use { it.readBytes() }
                if (bytes != null && bytes.isNotEmpty()) {
                    val mime = context.contentResolver.getType(uri) ?: "image/jpeg"
                    val ext = if (mime.contains("png")) "png" else if (mime.contains("mp4")) "mp4" else "jpg"
                    mediaFiles.add(store.mediaStorage.save(bytes, ext))
                }
            }
        }
    }

    val parsedBase = AppFormatting.parseDecimalInput(baseWeightText)?.takeIf { it > 0.0 }
    val previewBreakdown = remember(weightKind, parsedBase) {
        if (weightKind == WeightKind.bodyweight || parsedBase == null) null
        else {
            val sampleLogged = when (weightKind) {
                WeightKind.assisted -> 25.0
                WeightKind.added -> 15.0
                WeightKind.absolute -> parsedBase + 20.0
                WeightKind.bodyweight -> 0.0
            }
            Variant(exerciseId = exerciseId, equipment = "Preview", weightKind = weightKind, baseWeight = parsedBase)
                .machineLoadBreakdown(sampleLogged)
                ?.let { sampleLogged to it }
        }
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Surface(modifier = Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
            Scaffold(
                topBar = {
                    TopAppBar(
                        title = {
                            Text(stringResource(if (existingVariant == null) R.string.variants_add else R.string.variants_edit))
                        },
                        navigationIcon = {
                            IconButton(onClick = onDismiss) {
                                Icon(Icons.Filled.Close, contentDescription = stringResource(R.string.common_cancel))
                            }
                        },
                        actions = {
                            TextButton(
                                enabled = equipment.trim().isNotEmpty(),
                                onClick = {
                                    val parsedStep = if (!useDiscreteWeights && weightKind != WeightKind.bodyweight) {
                                        AppFormatting.parseDecimalInput(stepText)?.takeIf { it > 0.0 }
                                    } else {
                                        null
                                    }
                                    val parsedList = if (useDiscreteWeights && weightKind != WeightKind.bodyweight) {
                                        availableWeightsText.split(',', ';')
                                            .mapNotNull { AppFormatting.parseDecimalInput(it) }
                                            .filter { it >= 0.0 }
                                            .ifEmpty { null }
                                    } else {
                                        null
                                    }
                                    val variant = Variant(
                                        id = existingVariant?.id ?: UUID.randomUUID(),
                                        exerciseId = exerciseId,
                                        gymAvailability = availability,
                                        gymIds = if (availability == GymAvailability.allGyms) emptyList() else selectedGymIds.toList(),
                                        equipment = equipment.trim(),
                                        weightKind = weightKind,
                                        weightStep = parsedStep,
                                        baseWeight = if (weightKind == WeightKind.bodyweight) null else parsedBase,
                                        availableWeights = parsedList,
                                        settings = settings.trim(),
                                        externalVideoURL = videoUrl.trim().ifEmpty { null },
                                    )
                                    val saved = store.saveVariant(variant, localMediaFilenames = mediaFiles.toList())
                                    onSaved(saved)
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
                        GymSectionCard(header = stringResource(R.string.variants_equipment_header)) {
                            OutlinedTextField(
                                value = equipment,
                                onValueChange = { equipment = it },
                                label = { Text(stringResource(R.string.variants_equipment_label)) },
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth(),
                            )
                            Spacer(Modifier.height(8.dp))
                            FlowRow(
                                horizontalArrangement = Arrangement.spacedBy(6.dp),
                                verticalArrangement = Arrangement.spacedBy(4.dp),
                            ) {
                                StarterExerciseLibrary.standardEquipment.forEach { preset ->
                                    FilterChip(
                                        selected = equipment.equals(preset, ignoreCase = true),
                                        onClick = { equipment = preset },
                                        label = { Text(AppFormatting.localizedEquipment(preset, isGerman)) },
                                    )
                                }
                            }
                        }
                    }

                    item {
                        GymSectionCard(header = stringResource(R.string.variants_availability_header)) {
                            GymSegmentedSelector(
                                options = listOf(GymAvailability.allGyms, GymAvailability.selectedGyms),
                                selected = availability,
                                labelFor = {
                                    context.getString(
                                        if (it == GymAvailability.allGyms) R.string.variants_all_gyms else R.string.variants_selected_gyms,
                                    )
                                },
                                onSelect = { availability = it },
                            )
                            if (availability == GymAvailability.selectedGyms) {
                                Spacer(Modifier.height(8.dp))
                                if (state.snapshot.gyms.isEmpty()) {
                                    Text(
                                        text = stringResource(R.string.variants_no_gyms_hint),
                                        style = MaterialTheme.typography.bodySmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    )
                                } else {
                                    state.snapshot.gyms.forEach { gym ->
                                        val checked = gym.id in selectedGymIds
                                        Row(
                                            modifier = Modifier
                                                .fillMaxWidth()
                                                .clickable {
                                                    selectedGymIds = if (checked) selectedGymIds - gym.id else selectedGymIds + gym.id
                                                },
                                            verticalAlignment = Alignment.CenterVertically,
                                        ) {
                                            Checkbox(
                                                checked = checked,
                                                onCheckedChange = { isChecked ->
                                                    selectedGymIds = if (isChecked) selectedGymIds + gym.id else selectedGymIds - gym.id
                                                },
                                            )
                                            Text(gym.name)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    item {
                        GymSectionCard(header = stringResource(R.string.variants_weight_header)) {
                            FlowRow(
                                horizontalArrangement = Arrangement.spacedBy(6.dp),
                                verticalArrangement = Arrangement.spacedBy(4.dp),
                            ) {
                                WeightKind.entries.forEach { kind ->
                                    FilterChip(
                                        selected = weightKind == kind,
                                        onClick = { weightKind = kind },
                                        label = { Text(AppFormatting.weightKindLabel(kind, isGerman)) },
                                    )
                                }
                            }

                            if (weightKind != WeightKind.bodyweight) {
                                Spacer(Modifier.height(10.dp))
                                OutlinedTextField(
                                    value = baseWeightText,
                                    onValueChange = { baseWeightText = it },
                                    label = { Text(stringResource(R.string.variants_base_weight_label, state.weightUnit.rawValue)) },
                                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                                    singleLine = true,
                                    modifier = Modifier.fillMaxWidth(),
                                )
                                previewBreakdown?.let { (sample, breakdown) ->
                                    Spacer(Modifier.height(4.dp))
                                    Text(
                                        text = "${AppFormatting.formatWeight(sample, weightKind, state.weightUnit)} → ${
                                            AppFormatting.formatMachineLoadCue(breakdown, state.weightUnit, isGerman)
                                        }",
                                        style = MaterialTheme.typography.bodySmall,
                                        color = MaterialTheme.colorScheme.primary,
                                    )
                                }

                                Spacer(Modifier.height(10.dp))
                                GymSegmentedSelector(
                                    options = listOf(false, true),
                                    selected = useDiscreteWeights,
                                    labelFor = {
                                        context.getString(if (!it) R.string.variants_step_mode else R.string.variants_list_mode)
                                    },
                                    onSelect = { useDiscreteWeights = it },
                                )
                                Spacer(Modifier.height(8.dp))
                                if (!useDiscreteWeights) {
                                    OutlinedTextField(
                                        value = stepText,
                                        onValueChange = { stepText = it },
                                        label = { Text(stringResource(R.string.variants_step_label, state.weightUnit.rawValue)) },
                                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                                        singleLine = true,
                                        modifier = Modifier.fillMaxWidth(),
                                    )
                                } else {
                                    OutlinedTextField(
                                        value = availableWeightsText,
                                        onValueChange = { availableWeightsText = it },
                                        label = { Text(stringResource(R.string.variants_list_label)) },
                                        modifier = Modifier.fillMaxWidth(),
                                    )
                                }
                            }
                        }
                    }

                    item {
                        GymSectionCard(header = stringResource(R.string.variants_settings_media_header)) {
                            OutlinedTextField(
                                value = settings,
                                onValueChange = { settings = it },
                                label = { Text(stringResource(R.string.variants_settings_label)) },
                                minLines = 2,
                                modifier = Modifier.fillMaxWidth(),
                            )
                            Spacer(Modifier.height(8.dp))
                            OutlinedTextField(
                                value = videoUrl,
                                onValueChange = { videoUrl = it },
                                label = { Text(stringResource(R.string.variants_video_url_label)) },
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth(),
                            )
                            Spacer(Modifier.height(10.dp))
                            OutlinedButton(
                                onClick = {
                                    mediaPicker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                                },
                                modifier = Modifier.fillMaxWidth(),
                            ) {
                                Icon(Icons.Filled.AddPhotoAlternate, contentDescription = null)
                                Spacer(Modifier.width(6.dp))
                                Text(stringResource(R.string.variants_attach_photo))
                            }
                            mediaFiles.forEachIndexed { idx, filename ->
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                ) {
                                    Text(
                                        text = filename,
                                        style = MaterialTheme.typography.bodySmall,
                                        modifier = Modifier.weight(1f),
                                    )
                                    IconButton(onClick = {
                                        store.mediaStorage.delete(filename)
                                        mediaFiles.removeAt(idx)
                                    }) {
                                        Icon(
                                            Icons.Filled.Delete,
                                            contentDescription = stringResource(R.string.common_delete),
                                            tint = MaterialTheme.colorScheme.error,
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
