package at.leonhorner.justanothergymapp.ui.settings

import android.content.ClipboardManager
import android.content.Context
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.ContentPaste
import androidx.compose.material.icons.filled.EditNote
import androidx.compose.material.icons.filled.FolderOpen
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Checkbox
import androidx.compose.material3.ExperimentalMaterial3Api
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
import androidx.compose.runtime.mutableStateMapOf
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
import at.leonhorner.justanothergymapp.core.importing.AlphaProgressionImporter
import at.leonhorner.justanothergymapp.core.importing.CSVFileKind
import at.leonhorner.justanothergymapp.core.importing.CSVImportPreview
import at.leonhorner.justanothergymapp.core.importing.CSVSetKey
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymTagPill
import at.leonhorner.justanothergymapp.ui.components.dismissesKeyboard
import at.leonhorner.justanothergymapp.ui.theme.GymThemeTokens
import java.time.ZoneId
import java.util.UUID

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CSVImportSheet(
    store: GymStore,
    onDismiss: () -> Unit,
) {
    val state by store.state.collectAsState()
    val context = LocalContext.current

    var plansCSV by remember { mutableStateOf<String?>(null) }
    var workoutsCSV by remember { mutableStateOf<String?>(null) }
    var customCSV by remember { mutableStateOf<String?>(null) }
    var pendingFileKind by remember { mutableStateOf<CSVFileKind?>(null) }
    var manualPasteKind by remember { mutableStateOf<CSVFileKind?>(null) }
    var manualPasteText by remember { mutableStateOf("") }

    var feedbackMessage by remember { mutableStateOf<String?>(null) }
    var feedbackIsError by remember { mutableStateOf(false) }
    var preview by remember { mutableStateOf<CSVImportPreview?>(null) }
    val warmUpSelections = remember { mutableStateMapOf<CSVSetKey, Boolean>() }
    val mergeSelections = remember { mutableStateMapOf<UUID, UUID>() }
    var completionSummary by remember { mutableStateOf<String?>(null) }

    fun rebuildPreview(plans: String?, workouts: String?, custom: String?) {
        if (plans.isNullOrBlank() && workouts.isNullOrBlank() && custom.isNullOrBlank()) {
            preview = null
            return
        }
        val result = AlphaProgressionImporter.preview(
            plansCSV = plans,
            workoutsCSV = workouts,
            customExercisesCSV = custom,
            fallbackDate = store.now(),
            zone = ZoneId.systemDefault(),
        )
        preview = result
        warmUpSelections.clear()
        result.proposedWarmUps.forEach { warmUpSelections[it.key] = true }
        mergeSelections.clear()
        feedbackIsError = result.plans.isEmpty() && result.sessions.isEmpty() && result.exercises.isEmpty()
        feedbackMessage = context.getString(
            R.string.csv_analysis_summary,
            result.plans.size,
            result.sessions.size,
            result.exercises.size,
            result.warnings.size,
        )
    }

    fun assignText(raw: String, explicitKind: CSVFileKind?) {
        val detected = explicitKind ?: AlphaProgressionImporter.detectFileKind(raw)
        if (detected == null) {
            feedbackIsError = true
            feedbackMessage = context.getString(R.string.csv_unrecognized_format)
            return
        }
        when (detected) {
            CSVFileKind.plans -> plansCSV = raw
            CSVFileKind.workouts -> workoutsCSV = raw
            CSVFileKind.customExercises -> customCSV = raw
        }
        rebuildPreview(
            plans = if (detected == CSVFileKind.plans) raw else plansCSV,
            workouts = if (detected == CSVFileKind.workouts) raw else workoutsCSV,
            custom = if (detected == CSVFileKind.customExercises) raw else customCSV,
        )
    }

    val fileLauncher = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        val slot = pendingFileKind
        if (uri != null) {
            runCatching {
                val bytes = context.contentResolver.openInputStream(uri)?.use { it.readBytes() }
                    ?: error("Could not read selected file.")
                AlphaProgressionImporter.decodeCSVData(bytes)
                    ?: error(context.getString(R.string.csv_decode_failed))
            }.onSuccess { text ->
                assignText(text, slot)
            }.onFailure { err ->
                feedbackIsError = true
                feedbackMessage = err.message ?: context.getString(R.string.csv_decode_failed)
            }
        }
        pendingFileKind = null
    }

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
                        title = { Text(stringResource(R.string.settings_import_csv)) },
                        navigationIcon = {
                            IconButton(onClick = onDismiss) {
                                Icon(Icons.Filled.Close, contentDescription = stringResource(R.string.common_close))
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
                        GymSectionCard(header = stringResource(R.string.csv_quick_paste_header)) {
                            OutlinedButton(
                                onClick = {
                                    val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                                    val clip = cm.primaryClip?.getItemAt(0)?.coerceToText(context)?.toString()
                                    if (clip.isNullOrBlank()) {
                                        feedbackIsError = true
                                        feedbackMessage = context.getString(R.string.csv_clipboard_empty)
                                    } else {
                                        assignText(clip, null)
                                    }
                                },
                                modifier = Modifier.fillMaxWidth(),
                            ) {
                                Icon(Icons.Filled.ContentPaste, contentDescription = null)
                                Spacer(Modifier.width(6.dp))
                                Text(stringResource(R.string.csv_paste_auto_detect))
                            }
                        }
                    }

                    feedbackMessage?.let { msg ->
                        item {
                            val bg = if (feedbackIsError) MaterialTheme.colorScheme.errorContainer else GymThemeTokens.CompletedRowLight
                            val fg = if (feedbackIsError) MaterialTheme.colorScheme.onErrorContainer else GymThemeTokens.CompletedTextLight
                            Surface(color = bg, shape = MaterialTheme.shapes.medium, modifier = Modifier.fillMaxWidth()) {
                                Text(
                                    text = msg,
                                    color = fg,
                                    style = MaterialTheme.typography.bodyMedium,
                                    modifier = Modifier.padding(12.dp),
                                )
                            }
                        }
                    }

                    item {
                        CSVSlotCard(
                            title = stringResource(R.string.csv_slot_plans),
                            loadedLines = plansCSV?.lines()?.count { it.isNotBlank() },
                            onPickFile = {
                                pendingFileKind = CSVFileKind.plans
                                fileLauncher.launch(arrayOf("*/*"))
                            },
                            onManualPaste = {
                                manualPasteKind = CSVFileKind.plans
                                manualPasteText = plansCSV ?: ""
                            },
                        )
                    }

                    item {
                        CSVSlotCard(
                            title = stringResource(R.string.csv_slot_workouts),
                            loadedLines = workoutsCSV?.lines()?.count { it.isNotBlank() },
                            onPickFile = {
                                pendingFileKind = CSVFileKind.workouts
                                fileLauncher.launch(arrayOf("*/*"))
                            },
                            onManualPaste = {
                                manualPasteKind = CSVFileKind.workouts
                                manualPasteText = workoutsCSV ?: ""
                            },
                        )
                    }

                    item {
                        CSVSlotCard(
                            title = stringResource(R.string.csv_slot_custom_exercises),
                            loadedLines = customCSV?.lines()?.count { it.isNotBlank() },
                            onPickFile = {
                                pendingFileKind = CSVFileKind.customExercises
                                fileLauncher.launch(arrayOf("*/*"))
                            },
                            onManualPaste = {
                                manualPasteKind = CSVFileKind.customExercises
                                manualPasteText = customCSV ?: ""
                            },
                        )
                    }

                    val activePreview = preview
                    if (activePreview != null && activePreview.proposedWarmUps.isNotEmpty()) {
                        item {
                            GymSectionCard(header = stringResource(R.string.csv_warmups_header)) {
                                activePreview.proposedWarmUps.forEach { proposal ->
                                    val checked = warmUpSelections[proposal.key] == true
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .clickable { warmUpSelections[proposal.key] = !checked },
                                        verticalAlignment = Alignment.CenterVertically,
                                    ) {
                                        Checkbox(
                                            checked = checked,
                                            onCheckedChange = { warmUpSelections[proposal.key] = it },
                                        )
                                        Text(
                                            text = "${proposal.exerciseName}: ${proposal.firstWeight} → ${proposal.followingWeight}",
                                            style = MaterialTheme.typography.bodyMedium,
                                        )
                                    }
                                }
                            }
                        }
                    }

                    if (activePreview != null && activePreview.mergeCandidates.isNotEmpty()) {
                        item {
                            GymSectionCard(header = stringResource(R.string.csv_merge_header)) {
                                activePreview.mergeCandidates.forEach { candidate ->
                                    val checked = mergeSelections.containsKey(candidate.secondaryVariantId)
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .clickable {
                                                if (checked) mergeSelections.remove(candidate.secondaryVariantId)
                                                else mergeSelections[candidate.secondaryVariantId] = candidate.primaryVariantId
                                            },
                                        verticalAlignment = Alignment.CenterVertically,
                                    ) {
                                        Checkbox(
                                            checked = checked,
                                            onCheckedChange = { isChecked ->
                                                if (isChecked) mergeSelections[candidate.secondaryVariantId] = candidate.primaryVariantId
                                                else mergeSelections.remove(candidate.secondaryVariantId)
                                            },
                                        )
                                        Text(
                                            text = "${candidate.exerciseName}: ${candidate.secondaryEquipment} → ${candidate.primaryEquipment}",
                                            style = MaterialTheme.typography.bodyMedium,
                                        )
                                    }
                                }
                            }
                        }
                    }

                    if (activePreview != null &&
                        (activePreview.plans.isNotEmpty() || activePreview.sessions.isNotEmpty() || activePreview.exercises.isNotEmpty())
                    ) {
                        item {
                            Button(
                                onClick = {
                                    val confirmedKeys = warmUpSelections.filterValues { it }.keys
                                    val finalized = AlphaProgressionImporter.finalizeImport(
                                        preview = activePreview,
                                        confirmedWarmUpKeys = confirmedKeys,
                                        variantMerges = mergeSelections.toMap(),
                                        weightUnit = state.weightUnit,
                                    )
                                    store.mergeImportedSnapshot(finalized)
                                    completionSummary = context.getString(
                                        R.string.csv_import_done,
                                        finalized.plans.size,
                                        finalized.sessions.size,
                                        finalized.exercises.size,
                                    )
                                },
                                modifier = Modifier.fillMaxWidth(),
                            ) {
                                Text(stringResource(R.string.csv_import_confirm))
                            }
                        }
                    }
                }
            }
        }
    }

    manualPasteKind?.let { kind ->
        AlertDialog(
            onDismissRequest = { manualPasteKind = null },
            title = { Text(stringResource(R.string.csv_manual_paste_title)) },
            text = {
                OutlinedTextField(
                    value = manualPasteText,
                    onValueChange = { manualPasteText = it },
                    modifier = Modifier.fillMaxWidth(),
                    minLines = 6,
                )
            },
            confirmButton = {
                Button(
                    enabled = manualPasteText.isNotBlank(),
                    onClick = {
                        assignText(manualPasteText, kind)
                        manualPasteKind = null
                    },
                ) {
                    Text(stringResource(R.string.common_apply))
                }
            },
            dismissButton = {
                TextButton(onClick = { manualPasteKind = null }) {
                    Text(stringResource(R.string.common_cancel))
                }
            },
        )
    }

    completionSummary?.let { summary ->
        AlertDialog(
            onDismissRequest = {
                completionSummary = null
                onDismiss()
            },
            title = { Text(stringResource(R.string.csv_done_title)) },
            text = { Text(summary) },
            confirmButton = {
                Button(onClick = {
                    completionSummary = null
                    onDismiss()
                }) { Text(stringResource(R.string.common_ok)) }
            },
        )
    }
}

@Composable
private fun CSVSlotCard(
    title: String,
    loadedLines: Int?,
    onPickFile: () -> Unit,
    onManualPaste: () -> Unit,
) {
    GymSectionCard {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(title, style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold))
            if (loadedLines != null) {
                GymTagPill(
                    text = stringResource(R.string.csv_lines_loaded, loadedLines),
                    containerColor = GymThemeTokens.CompletedRowLight,
                    contentColor = GymThemeTokens.CompletedTextLight,
                )
            }
        }
        Spacer(Modifier.height(8.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            OutlinedButton(onClick = onPickFile, modifier = Modifier.weight(1f)) {
                Icon(Icons.Filled.FolderOpen, contentDescription = null)
                Spacer(Modifier.width(4.dp))
                Text(stringResource(R.string.csv_pick_file))
            }
            OutlinedButton(onClick = onManualPaste, modifier = Modifier.weight(1f)) {
                Icon(Icons.Filled.EditNote, contentDescription = null)
                Spacer(Modifier.width(4.dp))
                Text(stringResource(R.string.csv_paste_text))
            }
        }
    }
}
