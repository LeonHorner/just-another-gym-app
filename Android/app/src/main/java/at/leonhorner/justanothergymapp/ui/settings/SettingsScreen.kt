package at.leonhorner.justanothergymapp.ui.settings

import android.content.Intent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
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
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.FileDownload
import androidx.compose.material.icons.filled.FileUpload
import androidx.compose.material.icons.filled.Share
import androidx.compose.material.icons.filled.TableChart
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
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
import at.leonhorner.justanothergymapp.core.export.BackupMergePreview
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.data.AppAppearance
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.AppLanguage
import at.leonhorner.justanothergymapp.data.AppPreferences
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.ui.components.GymConfirmDialog
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymSectionDivider
import at.leonhorner.justanothergymapp.ui.components.GymSegmentedSelector
import at.leonhorner.justanothergymapp.ui.training.SessionDetailSheet
import at.leonhorner.justanothergymapp.ui.training.workoutTitle
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import kotlinx.coroutines.launch

@Composable
fun SettingsScreen(
    store: GymStore,
    preferences: AppPreferences,
    openCSVImportTrigger: Boolean = false,
    onConsumeCSVImportTrigger: () -> Unit = {},
    openBackupImportTrigger: Boolean = false,
    onConsumeBackupImportTrigger: () -> Unit = {},
) {
    val state by store.state.collectAsState()
    val prefState by preferences.state.collectAsState()
    val context = LocalContext.current
    val snackbarHostState = remember { SnackbarHostState() }
    val scope = rememberCoroutineScope()

    var showGymsSheet by remember { mutableStateOf(false) }
    var showWorkoutsSheet by remember { mutableStateOf(false) }
    var showCSVImportSheet by remember { mutableStateOf(false) }
    var backupPreview by remember { mutableStateOf<BackupMergePreview?>(null) }
    var backupError by remember { mutableStateOf<String?>(null) }
    var showDeleteWorkoutsDialog by remember { mutableStateOf(false) }
    var showDeletePlansDialog by remember { mutableStateOf(false) }
    var showDeleteAllDialog by remember { mutableStateOf(false) }

    val exportBackupLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.CreateDocument("application/json"),
    ) { uri ->
        if (uri != null) {
            runCatching {
                val json = store.exportBackupJson()
                context.contentResolver.openOutputStream(uri)?.use { out ->
                    out.write(json.toByteArray(Charsets.UTF_8))
                }
            }.onSuccess {
                scope.launch { snackbarHostState.showSnackbar(context.getString(R.string.settings_backup_exported)) }
            }.onFailure { err ->
                backupError = err.message ?: context.getString(R.string.settings_backup_error)
            }
        }
    }

    val importBackupLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenDocument(),
    ) { uri ->
        if (uri != null) {
            runCatching {
                val raw = context.contentResolver.openInputStream(uri)?.use { it.readBytes().toString(Charsets.UTF_8) }
                    ?: error("Could not read file.")
                store.previewBackup(raw)
            }.onSuccess { preview ->
                backupPreview = preview
            }.onFailure { err ->
                backupError = err.message ?: context.getString(R.string.settings_backup_error)
            }
        }
    }

    LaunchedEffect(openCSVImportTrigger) {
        if (openCSVImportTrigger) {
            showCSVImportSheet = true
            onConsumeCSVImportTrigger()
        }
    }

    LaunchedEffect(openBackupImportTrigger) {
        if (openBackupImportTrigger) {
            importBackupLauncher.launch(arrayOf("application/json", "*/*"))
            onConsumeBackupImportTrigger()
        }
    }

    val hasAnyData = state.snapshot.sessions.isNotEmpty() ||
        state.snapshot.plans.isNotEmpty() ||
        state.snapshot.exercises.isNotEmpty() ||
        state.snapshot.variants.isNotEmpty() ||
        state.snapshot.gyms.isNotEmpty()

    Scaffold(
        snackbarHost = { SnackbarHost(snackbarHostState) },
    ) { innerPadding ->
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding),
            contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            // Training
            item {
                GymSectionCard(header = stringResource(R.string.settings_section_training)) {
                    Text(
                        text = stringResource(R.string.settings_weight_unit),
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Spacer(Modifier.height(8.dp))
                    GymSegmentedSelector(
                        options = WeightUnit.entries,
                        selected = state.weightUnit,
                        labelFor = { it.rawValue },
                        onSelect = { store.setWeightUnit(it) },
                    )
                    GymSectionDivider()
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.SpaceBetween,
                    ) {
                        Text(
                            text = stringResource(R.string.settings_show_rir),
                            style = MaterialTheme.typography.bodyLarge,
                            modifier = Modifier.weight(1f),
                        )
                        Switch(
                            checked = state.showRIRColumn,
                            onCheckedChange = { store.setShowRIRColumn(it) },
                        )
                    }
                    GymSectionDivider()
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { showGymsSheet = true }
                            .padding(vertical = 6.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(
                            text = stringResource(R.string.settings_gyms),
                            style = MaterialTheme.typography.bodyLarge,
                            modifier = Modifier.weight(1f),
                        )
                        Text(
                            text = "${state.snapshot.gyms.size}",
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                        Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
            }

            // Appearance & Language
            item {
                GymSectionCard(header = stringResource(R.string.settings_section_appearance_language)) {
                    Text(
                        text = stringResource(R.string.settings_appearance),
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Spacer(Modifier.height(8.dp))
                    GymSegmentedSelector(
                        options = AppAppearance.entries,
                        selected = prefState.appearance,
                        labelFor = {
                            when (it) {
                                AppAppearance.SYSTEM -> context.getString(R.string.settings_system)
                                AppAppearance.LIGHT -> context.getString(R.string.settings_light)
                                AppAppearance.DARK -> context.getString(R.string.settings_dark)
                            }
                        },
                        onSelect = { preferences.setAppearance(it) },
                    )
                    GymSectionDivider()
                    Text(
                        text = stringResource(R.string.settings_language),
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Spacer(Modifier.height(8.dp))
                    GymSegmentedSelector(
                        options = AppLanguage.entries,
                        selected = prefState.language,
                        labelFor = {
                            when (it) {
                                AppLanguage.SYSTEM -> context.getString(R.string.settings_system)
                                AppLanguage.ENGLISH -> "English"
                                AppLanguage.GERMAN -> "Deutsch"
                            }
                        },
                        onSelect = { preferences.setLanguage(it) },
                    )
                }
            }

            // Backup & Data
            item {
                GymSectionCard(header = stringResource(R.string.settings_section_backup)) {
                    SettingsActionRow(
                        label = stringResource(R.string.settings_manage_workouts),
                        trailing = "${state.snapshot.sessions.size}",
                        onClick = { showWorkoutsSheet = true },
                    )
                    GymSectionDivider()
                    SettingsActionRow(
                        icon = Icons.Filled.FileUpload,
                        label = stringResource(R.string.settings_export_backup),
                        onClick = { exportBackupLauncher.launch("just-another-gym-app-backup.json") },
                    )
                    GymSectionDivider()
                    SettingsActionRow(
                        icon = Icons.Filled.Share,
                        label = stringResource(R.string.settings_share_backup),
                        onClick = {
                            val json = store.exportBackupJson()
                            val intent = Intent(Intent.ACTION_SEND).apply {
                                type = "application/json"
                                putExtra(Intent.EXTRA_SUBJECT, context.getString(R.string.app_name))
                                putExtra(Intent.EXTRA_TEXT, json)
                            }
                            context.startActivity(Intent.createChooser(intent, null))
                        },
                    )
                    GymSectionDivider()
                    SettingsActionRow(
                        icon = Icons.Filled.FileDownload,
                        label = stringResource(R.string.settings_import_backup),
                        onClick = { importBackupLauncher.launch(arrayOf("application/json", "*/*")) },
                    )
                    GymSectionDivider()
                    SettingsActionRow(
                        icon = Icons.Filled.TableChart,
                        label = stringResource(R.string.settings_import_csv),
                        onClick = { showCSVImportSheet = true },
                    )
                }
            }

            // Delete data
            item {
                GymSectionCard(header = stringResource(R.string.settings_section_delete)) {
                    SettingsActionRow(
                        icon = Icons.Filled.Delete,
                        label = stringResource(R.string.settings_delete_workouts),
                        isDestructive = true,
                        enabled = state.snapshot.sessions.isNotEmpty(),
                        onClick = { showDeleteWorkoutsDialog = true },
                    )
                    GymSectionDivider()
                    SettingsActionRow(
                        icon = Icons.Filled.Delete,
                        label = stringResource(R.string.settings_delete_plans),
                        isDestructive = true,
                        enabled = state.snapshot.plans.isNotEmpty(),
                        onClick = { showDeletePlansDialog = true },
                    )
                    GymSectionDivider()
                    SettingsActionRow(
                        icon = Icons.Filled.Warning,
                        label = stringResource(R.string.settings_delete_all),
                        isDestructive = true,
                        enabled = hasAnyData,
                        onClick = { showDeleteAllDialog = true },
                    )
                }
            }

            // Privacy
            item {
                GymSectionCard(header = stringResource(R.string.settings_section_privacy)) {
                    Text(
                        text = stringResource(R.string.settings_privacy_body),
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
        }
    }

    if (showGymsSheet) {
        GymsManagementSheet(store = store, onDismiss = { showGymsSheet = false })
    }

    if (showWorkoutsSheet) {
        ManageWorkoutsSheet(store = store, onDismiss = { showWorkoutsSheet = false })
    }

    if (showCSVImportSheet) {
        CSVImportSheet(store = store, onDismiss = { showCSVImportSheet = false })
    }

    backupPreview?.let { preview ->
        BackupImportPreviewSheet(
            preview = preview,
            onConfirm = {
                store.mergeImportedSnapshot(preview.document.snapshot)
                backupPreview = null
                scope.launch { snackbarHostState.showSnackbar(context.getString(R.string.settings_backup_imported)) }
            },
            onDismiss = { backupPreview = null },
        )
    }

    backupError?.let { msg ->
        AlertDialog(
            onDismissRequest = { backupError = null },
            title = { Text(stringResource(R.string.settings_backup_error)) },
            text = { Text(msg) },
            confirmButton = {
                TextButton(onClick = { backupError = null }) {
                    Text(stringResource(R.string.common_ok))
                }
            },
        )
    }

    if (showDeleteWorkoutsDialog) {
        GymConfirmDialog(
            title = stringResource(R.string.settings_delete_workouts_confirm_title),
            message = stringResource(R.string.settings_delete_workouts_confirm_msg),
            confirmLabel = stringResource(R.string.settings_delete_workouts),
            cancelLabel = stringResource(R.string.common_cancel),
            onConfirm = {
                store.deleteAllSessions()
                showDeleteWorkoutsDialog = false
                scope.launch { snackbarHostState.showSnackbar(context.getString(R.string.settings_deleted_workouts)) }
            },
            onDismiss = { showDeleteWorkoutsDialog = false },
        )
    }

    if (showDeletePlansDialog) {
        GymConfirmDialog(
            title = stringResource(R.string.settings_delete_plans_confirm_title),
            message = stringResource(R.string.settings_delete_plans_confirm_msg),
            confirmLabel = stringResource(R.string.settings_delete_plans),
            cancelLabel = stringResource(R.string.common_cancel),
            onConfirm = {
                store.deleteAllPlans()
                showDeletePlansDialog = false
                scope.launch { snackbarHostState.showSnackbar(context.getString(R.string.settings_deleted_plans)) }
            },
            onDismiss = { showDeletePlansDialog = false },
        )
    }

    if (showDeleteAllDialog) {
        GymConfirmDialog(
            title = stringResource(R.string.settings_delete_all_confirm_title),
            message = stringResource(R.string.settings_delete_all_confirm_msg),
            confirmLabel = stringResource(R.string.settings_delete_all),
            cancelLabel = stringResource(R.string.common_cancel),
            onConfirm = {
                store.deleteAllData()
                store.addStandardExercises(useGerman = AppFormatting.isGermanLocale())
                showDeleteAllDialog = false
                scope.launch { snackbarHostState.showSnackbar(context.getString(R.string.settings_deleted_all)) }
            },
            onDismiss = { showDeleteAllDialog = false },
        )
    }
}

@Composable
private fun SettingsActionRow(
    label: String,
    icon: androidx.compose.ui.graphics.vector.ImageVector? = null,
    trailing: String? = null,
    isDestructive: Boolean = false,
    enabled: Boolean = true,
    onClick: () -> Unit,
) {
    val contentColor = when {
        !enabled -> MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.45f)
        isDestructive -> MaterialTheme.colorScheme.error
        else -> MaterialTheme.colorScheme.onSurface
    }
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(enabled = enabled, onClick = onClick)
            .padding(vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (icon != null) {
            Icon(icon, contentDescription = null, tint = contentColor)
            Spacer(Modifier.width(12.dp))
        }
        Text(
            text = label,
            style = MaterialTheme.typography.bodyLarge,
            color = contentColor,
            modifier = Modifier.weight(1f),
        )
        if (trailing != null) {
            Text(trailing, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ManageWorkoutsSheet(
    store: GymStore,
    onDismiss: () -> Unit,
) {
    val state by store.state.collectAsState()
    val dateFormatter = DateTimeFormatter.ofLocalizedDateTime(FormatStyle.MEDIUM, FormatStyle.SHORT)
        .withZone(ZoneId.systemDefault())
    val ordered = state.snapshot.sessions.sortedByDescending { it.startedAt }
    var openedSession by remember { mutableStateOf<WorkoutSession?>(null) }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Surface(modifier = Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
            Scaffold(
                topBar = {
                    TopAppBar(
                        title = { Text(stringResource(R.string.settings_manage_workouts)) },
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
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    items(ordered, key = { it.id }) { session ->
                        GymSectionCard(modifier = Modifier.clickable { openedSession = session }) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(
                                        text = workoutTitle(session, state.snapshot),
                                        style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
                                    )
                                    Text(
                                        text = "${dateFormatter.format(session.startedAt)}\n${
                                            stringResource(R.string.home_exercise_count, session.exercises.size)
                                        } · ${AppFormatting.formatDuration(session.durationSeconds)}",
                                        style = MaterialTheme.typography.bodySmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    )
                                }
                                Icon(
                                    Icons.Filled.ChevronRight,
                                    contentDescription = null,
                                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            }
                        }
                    }
                }
            }
        }
    }

    openedSession?.let { session ->
        SessionDetailSheet(store = store, session = session, onDismiss = { openedSession = null })
    }
}
