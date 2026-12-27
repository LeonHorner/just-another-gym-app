package at.leonhorner.justanothergymapp.ui.exercises

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.AddPhotoAlternate
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Checkbox
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.ExerciseInstructions
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.PlateLoading
import at.leonhorner.justanothergymapp.core.model.ReferenceVideoLink
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.expressedIn
import at.leonhorner.justanothergymapp.core.model.stepFromKilograms
import at.leonhorner.justanothergymapp.core.model.storedFrom
import at.leonhorner.justanothergymapp.core.model.toKilograms
import at.leonhorner.justanothergymapp.core.model.weightUnitForGym
import at.leonhorner.justanothergymapp.core.model.weightUnitForVariant
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.AttachmentDraft
import at.leonhorner.justanothergymapp.data.EquipmentCatalog
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.WeightIncrementForm
import at.leonhorner.justanothergymapp.ui.components.GymFilterChip
import at.leonhorner.justanothergymapp.ui.components.GymFullScreenSheet
import at.leonhorner.justanothergymapp.ui.components.GymOutlinedButton
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymSegmentedSelector
import java.util.UUID
import kotlinx.coroutines.launch

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun VariantEditorSheet(
    store: GymStore,
    exerciseId: UUID,
    existingVariant: Variant?,
    defaultGymId: UUID? = null,
    /** Unit of the inputs, or `null` for the unit of the gyms the variant belongs to. */
    weightUnit: WeightUnit? = null,
    onSaved: (Variant) -> Unit = {},
    onDismiss: () -> Unit,
) {
    val state by store.state.collectAsState()
    val context = LocalContext.current
    val resources = LocalResources.current
    val isGerman = AppFormatting.isGermanLocale()

    var name by remember { mutableStateOf(existingVariant?.name.orEmpty()) }
    var equipment by remember {
        mutableStateOf(EquipmentCatalog.resolve(existingVariant?.equipment ?: ""))
    }
    var addedEquipmentTypes by remember { mutableStateOf(emptyList<String>()) }
    var showNewEquipmentDialog by remember { mutableStateOf(false) }
    val customEquipmentTypes =
        remember(state.snapshot.variants, addedEquipmentTypes) {
            EquipmentCatalog.customTypes(
                state.snapshot.variants.map { it.equipment } + addedEquipmentTypes
            )
        }
    var availability by remember {
        mutableStateOf(existingVariant?.gymAvailability ?: GymAvailability.selectedGyms)
    }
    var selectedGymIds by remember {
        mutableStateOf(
            when {
                existingVariant != null -> existingVariant.gymIds.toSet()
                defaultGymId != null -> setOf(defaultGymId)
                else -> emptySet()
            }
        )
    }
    // Fixed while the editor is open, because the entered numbers would otherwise change their
    // meaning.
    val unit = remember {
        weightUnit
            ?: existingVariant?.let(state.snapshot::weightUnitForVariant)
            ?: state.snapshot.weightUnitForGym(defaultGymId)
    }
    val shownVariant = remember { existingVariant?.expressedIn(unit) }
    var weightKind by remember {
        mutableStateOf(existingVariant?.weightKind ?: WeightKind.absolute)
    }
    var baseWeightText by remember {
        mutableStateOf(
            shownVariant?.normalizedBaseWeight?.let { AppFormatting.formatNumber(it) } ?: ""
        )
    }
    var increment by remember {
        mutableStateOf(
            if (shownVariant == null) {
                WeightIncrementForm(weightStep = unit.stepFromKilograms(2.5))
            } else {
                WeightIncrementForm(
                    shownVariant.weightStep,
                    shownVariant.normalizedAvailableWeights,
                )
            }
        )
    }
    var usesPlates by remember { mutableStateOf(existingVariant?.plateLoading != null) }
    var plateLoading by remember {
        mutableStateOf(existingVariant?.plateLoading ?: PlateLoading.perSide)
    }
    // Assisted and body weight variants have no plates to load.
    val canUsePlates = weightKind == WeightKind.absolute || weightKind == WeightKind.added
    val selectedPlateLoading = plateLoading.takeIf { canUsePlates && usesPlates }
    val usesWeight = weightKind != WeightKind.bodyweight

    fun selectEquipment(type: String) {
        // Suggests the matching weight type for new variants only. Existing history keeps its type.
        if (existingVariant == null) {
            if (type == EquipmentCatalog.BODYWEIGHT && weightKind == WeightKind.absolute) {
                weightKind = WeightKind.bodyweight
            } else if (
                equipment == EquipmentCatalog.BODYWEIGHT &&
                    type != equipment &&
                    weightKind == WeightKind.bodyweight
            ) {
                weightKind = WeightKind.absolute
            }
        }
        equipment = type
    }
    var settings by remember { mutableStateOf(existingVariant?.settings ?: "") }
    var videoUrl by remember { mutableStateOf(existingVariant?.externalVideoURL ?: "") }
    var ownSetup by remember { mutableStateOf(existingVariant?.setup) }
    var ownExecution by remember { mutableStateOf(existingVariant?.execution) }
    // Follows the selection above, so a new variant shows the matching text right away.
    val standardInstructions =
        remember(state.snapshot.exercises, equipment, weightKind) {
            store.standardInstructions(
                Variant(
                    id = existingVariant?.id ?: UUID.randomUUID(),
                    exerciseId = exerciseId,
                    equipment = equipment,
                    weightKind = weightKind,
                )
            )
        }
    var attachments by remember {
        mutableStateOf(
            AttachmentDraft(existingVariant?.let { state.localMediaByVariant[it.id] }.orEmpty())
        )
    }

    val mediaPicker =
        rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri: Uri? ->
            if (uri != null) {
                runCatching {
                    val bytes = context.contentResolver.openInputStream(uri)?.use { it.readBytes() }
                    if (bytes != null && bytes.isNotEmpty()) {
                        val mime = context.contentResolver.getType(uri) ?: "image/jpeg"
                        val ext =
                            if (mime.contains("png")) "png"
                            else if (mime.contains("mp4")) "mp4" else "jpg"
                        attachments = attachments.add(store.mediaStorage.save(bytes, ext))
                    }
                }
            }
        }

    val parsedBase = AppFormatting.parseDecimalInput(baseWeightText)?.takeIf { it > 0.0 }
    val previewBreakdown =
        remember(weightKind, parsedBase) {
            if (weightKind == WeightKind.bodyweight || parsedBase == null) null
            else {
                val sampleLogged =
                    when (weightKind) {
                        WeightKind.assisted -> 25.0
                        WeightKind.added -> 15.0
                        WeightKind.absolute -> parsedBase + 20.0
                        WeightKind.bodyweight -> 0.0
                    }
                val sampleKilograms = unit.toKilograms(sampleLogged)
                Variant(
                        exerciseId = exerciseId,
                        equipment = "Preview",
                        weightKind = weightKind,
                        baseWeight = parsedBase,
                    )
                    .storedFrom(unit)
                    .machineLoadBreakdown(sampleKilograms)
                    ?.let { sampleKilograms to it }
            }
        }

    val templates = state.snapshot.variants.filter { it.exerciseId == exerciseId }
    var templateId by remember { mutableStateOf<UUID?>(null) }

    /** Settings, name and gyms belong to the single machine and are not copied. */
    fun copyValues(template: Variant) {
        val shown = template.expressedIn(unit)
        templateId = template.id
        equipment = EquipmentCatalog.resolve(template.equipment)
        weightKind = template.weightKind
        increment = WeightIncrementForm(shown.weightStep, shown.normalizedAvailableWeights)
        baseWeightText =
            shown.normalizedBaseWeight?.let { AppFormatting.formatNumber(it) }.orEmpty()
        usesPlates = template.plateLoading != null
        plateLoading = template.plateLoading ?: PlateLoading.perSide
    }

    val input =
        listOf(
            name,
            equipment,
            availability,
            selectedGymIds,
            weightKind,
            baseWeightText,
            increment,
            settings,
            videoUrl,
            ownSetup,
            ownExecution,
            selectedPlateLoading,
        )
    val initialInput = remember { input }

    GymFullScreenSheet(
        title =
            stringResource(
                if (existingVariant == null) R.string.variants_add else R.string.variants_edit
            ),
        onDismiss = {
            attachments.obsoleteAfterDiscarding.forEach(store.mediaStorage::delete)
            onDismiss()
        },
        hasUnsavedChanges = input != initialInput || attachments.hasChanges,
        closeLabel = stringResource(R.string.common_cancel),
        actions = {
            TextButton(
                enabled =
                    equipment.isNotEmpty() &&
                        (!usesWeight || increment.isValid) &&
                        ReferenceVideoLink.isValid(videoUrl),
                onClick = {
                    val variant =
                        Variant(
                                id = existingVariant?.id ?: UUID.randomUUID(),
                                exerciseId = exerciseId,
                                gymAvailability = availability,
                                gymIds =
                                    if (availability == GymAvailability.allGyms) emptyList()
                                    else selectedGymIds.toList(),
                                equipment = equipment,
                                weightKind = weightKind,
                                weightStep = increment.weightStep.takeIf { usesWeight },
                                baseWeight = parsedBase.takeIf { usesWeight },
                                availableWeights = increment.availableWeights.takeIf { usesWeight },
                                settings = settings.trim(),
                                externalVideoURL = ReferenceVideoLink.url(videoUrl),
                                setup =
                                    ExerciseInstructions.ownText(
                                        ownSetup,
                                        standardInstructions?.setup,
                                    ),
                                execution =
                                    ExerciseInstructions.ownText(
                                        ownExecution,
                                        standardInstructions?.execution,
                                    ),
                                plateLoading = selectedPlateLoading,
                                name = name,
                            )
                            .storedFrom(unit, original = existingVariant)
                    val saved =
                        store.saveVariant(variant, localMediaFilenames = attachments.current)
                    attachments.obsoleteAfterSaving.forEach(store.mediaStorage::delete)
                    onSaved(saved)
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
            if (existingVariant == null && templates.isNotEmpty()) {
                item {
                    TemplateCard(state.snapshot, templates, templateId, onChoose = ::copyValues)
                }
            }

            item {
                GymSectionCard(header = stringResource(R.string.variants_equipment_header)) {
                    OutlinedTextField(
                        value = name,
                        onValueChange = { name = it },
                        label = { Text(stringResource(R.string.variants_name_label)) },
                        placeholder = { Text(stringResource(R.string.variants_name_placeholder)) },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth().padding(bottom = 8.dp),
                    )
                    EquipmentChips(EquipmentCatalog.presets, equipment, ::selectEquipment)
                    Text(
                        text = stringResource(R.string.variants_equipment_custom),
                        style = MaterialTheme.typography.titleSmall,
                        modifier = Modifier.padding(top = 12.dp).semantics { heading() },
                    )
                    EquipmentChips(customEquipmentTypes, equipment, ::selectEquipment)
                    TextButton(onClick = { showNewEquipmentDialog = true }) {
                        Icon(Icons.Filled.Add, contentDescription = null)
                        Spacer(Modifier.width(6.dp))
                        Text(stringResource(R.string.variants_equipment_add))
                    }
                }
            }

            item {
                GymSectionCard(header = stringResource(R.string.variants_availability_header)) {
                    GymSegmentedSelector(
                        options = listOf(GymAvailability.allGyms, GymAvailability.selectedGyms),
                        selected = availability,
                        labelFor = {
                            resources.getString(
                                if (it == GymAvailability.allGyms) R.string.variants_all_gyms
                                else R.string.variants_selected_gyms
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
                                    modifier =
                                        Modifier.fillMaxWidth().clickable {
                                            selectedGymIds =
                                                if (checked) selectedGymIds - gym.id
                                                else selectedGymIds + gym.id
                                        },
                                    verticalAlignment = Alignment.CenterVertically,
                                ) {
                                    Checkbox(
                                        checked = checked,
                                        onCheckedChange = { isChecked ->
                                            selectedGymIds =
                                                if (isChecked) selectedGymIds + gym.id
                                                else selectedGymIds - gym.id
                                        },
                                    )
                                    Text(gym.name)
                                }
                            }
                            if (selectedGymIds.isEmpty()) {
                                Text(
                                    text = stringResource(R.string.variants_unassigned_hint),
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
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
                            GymFilterChip(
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
                            label = {
                                Text(
                                    stringResource(
                                        R.string.variants_base_weight_label,
                                        unit.rawValue,
                                    )
                                )
                            },
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                            singleLine = true,
                            modifier = Modifier.fillMaxWidth(),
                        )
                        previewBreakdown?.let { (sample, breakdown) ->
                            Spacer(Modifier.height(4.dp))
                            Text(
                                text =
                                    "${AppFormatting.formatWeight(sample, weightKind, unit)} → ${
                                    AppFormatting.formatMachineLoadCue(breakdown, unit, isGerman)
                                }",
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.primary,
                            )
                        }

                        Spacer(Modifier.height(10.dp))
                        WeightIncrementFields(increment, unit, onChange = { increment = it })
                    }
                }
            }

            if (canUsePlates) {
                item {
                    PlatesCard(
                        usesPlates = usesPlates,
                        loading = plateLoading,
                        hasBaseWeight = weightKind == WeightKind.absolute,
                        onUsesPlatesChange = { usesPlates = it },
                        onLoadingChange = { plateLoading = it },
                    )
                }
            }

            item {
                GymSectionCard(header = stringResource(R.string.exercises_instructions)) {
                    InstructionFields(standardInstructions, ownSetup, ownExecution) {
                        setup,
                        execution ->
                        ownSetup = setup
                        ownExecution = execution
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
                        isError = !ReferenceVideoLink.isValid(videoUrl),
                        supportingText =
                            if (ReferenceVideoLink.isValid(videoUrl)) {
                                null
                            } else {
                                { Text(stringResource(R.string.variants_video_url_error)) }
                            },
                        modifier = Modifier.fillMaxWidth(),
                    )
                    Spacer(Modifier.height(10.dp))
                    GymOutlinedButton(
                        onClick = {
                            mediaPicker.launch(
                                PickVisualMediaRequest(
                                    ActivityResultContracts.PickVisualMedia.ImageOnly
                                )
                            )
                        },
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Icon(Icons.Filled.AddPhotoAlternate, contentDescription = null)
                        Spacer(Modifier.width(6.dp))
                        Text(stringResource(R.string.variants_attach_photo))
                    }
                    attachments.current.forEach { filename ->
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
                            IconButton(onClick = { attachments = attachments.remove(filename) }) {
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
    if (showNewEquipmentDialog) {
        NewEquipmentDialog(
            onAdd = { newType ->
                val type = EquipmentCatalog.resolve(newType, customEquipmentTypes)
                addedEquipmentTypes = addedEquipmentTypes + type
                selectEquipment(type)
                showNewEquipmentDialog = false
            },
            onDismiss = { showNewEquipmentDialog = false },
        )
    }
}

/** Fills the editor of a new variant with the values of another one of the exercise. */
@Composable
private fun TemplateCard(
    snapshot: GymDataSnapshot,
    templates: List<Variant>,
    chosenId: UUID?,
    onChoose: (Variant) -> Unit,
) {
    var isOpen by remember { mutableStateOf(false) }
    val chosen = templates.firstOrNull { it.id == chosenId }
    GymSectionCard(footer = stringResource(R.string.variants_copy_hint)) {
        Box {
            GymOutlinedButton(onClick = { isOpen = true }, modifier = Modifier.fillMaxWidth()) {
                Text(
                    chosen?.let {
                        stringResource(
                            R.string.variants_copied_from,
                            snapshot.distinctVariantName(it, templates),
                        )
                    } ?: stringResource(R.string.variants_copy_from)
                )
            }
            DropdownMenu(expanded = isOpen, onDismissRequest = { isOpen = false }) {
                templates.forEach { template ->
                    DropdownMenuItem(
                        text = { Text(snapshot.distinctVariantName(template, templates)) },
                        onClick = {
                            isOpen = false
                            onChoose(template)
                        },
                    )
                }
            }
        }
    }
}

@Composable
private fun PlatesCard(
    usesPlates: Boolean,
    loading: PlateLoading,
    hasBaseWeight: Boolean,
    onUsesPlatesChange: (Boolean) -> Unit,
    onLoadingChange: (PlateLoading) -> Unit,
) {
    val perSideLabel = stringResource(R.string.plates_per_side)
    val totalLabel = stringResource(R.string.plates_total)
    GymSectionCard(
        header = stringResource(R.string.plates_header),
        footer =
            stringResource(
                if (usesPlates && hasBaseWeight) R.string.plates_variant_hint_base
                else R.string.plates_variant_hint
            ),
    ) {
        Row(
            modifier =
                Modifier.fillMaxWidth()
                    .toggleable(
                        value = usesPlates,
                        role = Role.Switch,
                        onValueChange = onUsesPlatesChange,
                    ),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(stringResource(R.string.plates_use), modifier = Modifier.weight(1f))
            Switch(checked = usesPlates, onCheckedChange = null)
        }
        if (usesPlates) {
            Spacer(Modifier.height(10.dp))
            GymSegmentedSelector(
                options = PlateLoading.entries,
                selected = loading,
                labelFor = { if (it == PlateLoading.perSide) perSideLabel else totalLabel },
                onSelect = onLoadingChange,
            )
        }
    }
}

@Composable
private fun NewEquipmentDialog(onAdd: (String) -> Unit, onDismiss: () -> Unit) {
    var name by remember { mutableStateOf("") }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.variants_equipment_new_title)) },
        text = {
            OutlinedTextField(
                value = name,
                onValueChange = { name = it },
                label = { Text(stringResource(R.string.variants_equipment_label)) },
                supportingText = { Text(stringResource(R.string.variants_equipment_new_hint)) },
                singleLine = true,
                modifier = Modifier.fillMaxWidth(),
            )
        },
        confirmButton = {
            Button(enabled = name.isNotBlank(), onClick = { onAdd(name) }) {
                Text(stringResource(R.string.common_add))
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text(stringResource(R.string.common_cancel)) }
        },
    )
}

/** Either a weight step or a list of fixed weights. Only the selected mode is shown and stored. */
@Composable
private fun WeightIncrementFields(
    form: WeightIncrementForm,
    unit: WeightUnit,
    onChange: (WeightIncrementForm) -> Unit,
) {
    val stepLabel = stringResource(R.string.variants_step_mode)
    val fixedLabel = stringResource(R.string.variants_list_mode)
    var focusedEntryId by remember { mutableStateOf<UUID?>(null) }

    Text(
        stringResource(R.string.variants_increment_title),
        style = MaterialTheme.typography.titleSmall,
    )
    Spacer(Modifier.height(6.dp))
    GymSegmentedSelector(
        options = WeightIncrementForm.Mode.entries,
        selected = form.mode,
        labelFor = { if (it == WeightIncrementForm.Mode.Step) stepLabel else fixedLabel },
        onSelect = { onChange(form.copy(mode = it)) },
    )
    Text(
        text =
            stringResource(
                if (form.mode == WeightIncrementForm.Mode.Step) R.string.variants_step_hint
                else R.string.variants_list_hint
            ),
        style = MaterialTheme.typography.bodySmall,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        modifier = Modifier.padding(vertical = 6.dp),
    )

    if (form.mode == WeightIncrementForm.Mode.Step) {
        OutlinedTextField(
            value = form.stepText,
            onValueChange = { onChange(form.copy(stepText = it)) },
            label = { Text(stringResource(R.string.variants_step_label, unit.rawValue)) },
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
            singleLine = true,
            modifier = Modifier.fillMaxWidth(),
        )
    } else {
        form.entries.forEach { entry ->
            key(entry.id) {
                val focusRequester = remember { FocusRequester() }
                LaunchedEffect(focusedEntryId) {
                    if (focusedEntryId == entry.id) {
                        focusRequester.requestFocus()
                        focusedEntryId = null
                    }
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    OutlinedTextField(
                        value = entry.text,
                        onValueChange = { onChange(form.changeEntry(entry.id, it)) },
                        label = {
                            Text("${stringResource(R.string.workout_weight)} (${unit.rawValue})")
                        },
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                        singleLine = true,
                        modifier = Modifier.weight(1f).focusRequester(focusRequester),
                    )
                    IconButton(onClick = { onChange(form.removeEntry(entry.id)) }) {
                        Icon(
                            Icons.Filled.Delete,
                            contentDescription =
                                stringResource(R.string.variants_list_remove, entry.text),
                            tint = MaterialTheme.colorScheme.error,
                        )
                    }
                }
            }
        }
        GymOutlinedButton(
            onClick = {
                val changed = form.addEntry()
                onChange(changed)
                focusedEntryId = changed.emptyEntryId
            },
            modifier = Modifier.fillMaxWidth().padding(top = 6.dp),
        ) {
            Icon(Icons.Filled.Add, contentDescription = null)
            Spacer(Modifier.width(6.dp))
            Text(stringResource(R.string.variants_list_add))
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun EquipmentChips(types: List<String>, selected: String, onSelect: (String) -> Unit) {
    val isGerman = AppFormatting.isGermanLocale()
    FlowRow(
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        types.forEach { type ->
            GymFilterChip(
                selected = selected == type,
                onClick = { onSelect(type) },
                leadingIcon =
                    if (selected == type) {
                        {
                            Icon(
                                Icons.Filled.Check,
                                contentDescription = null,
                                modifier = Modifier.size(18.dp),
                            )
                        }
                    } else {
                        null
                    },
                label = {
                    Text(
                        if (type == EquipmentCatalog.BODYWEIGHT) {
                            stringResource(R.string.variants_equipment_none)
                        } else {
                            AppFormatting.localizedEquipment(type, isGerman)
                        }
                    )
                },
            )
        }
    }
}
