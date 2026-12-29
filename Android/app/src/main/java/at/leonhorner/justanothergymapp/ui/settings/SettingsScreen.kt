package at.leonhorner.justanothergymapp.ui.settings

import android.content.Context
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.annotation.StringRes
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.TrendingUp
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.FileDownload
import androidx.compose.material.icons.filled.FileUpload
import androidx.compose.material.icons.filled.FitnessCenter
import androidx.compose.material.icons.filled.History
import androidx.compose.material.icons.filled.LocationOn
import androidx.compose.material.icons.filled.MonitorWeight
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.Hyphens
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.export.BackupMergePreview
import at.leonhorner.justanothergymapp.core.export.BackupStatus
import at.leonhorner.justanothergymapp.core.export.MediaBackup
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.data.AppAppearance
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.AppLanguage
import at.leonhorner.justanothergymapp.data.AppPreferences
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.MediaBackupArchive
import at.leonhorner.justanothergymapp.data.UnpackedMediaBackup
import at.leonhorner.justanothergymapp.data.WorkoutColumn
import at.leonhorner.justanothergymapp.health.HealthFeature
import at.leonhorner.justanothergymapp.health.HealthSync
import at.leonhorner.justanothergymapp.ui.bodyweight.TurnOffBodyWeightDialog
import at.leonhorner.justanothergymapp.ui.bodyweight.turnOffBodyWeight
import at.leonhorner.justanothergymapp.ui.components.GymChevron
import at.leonhorner.justanothergymapp.ui.components.GymConfirmDialog
import at.leonhorner.justanothergymapp.ui.components.GymIconBadge
import at.leonhorner.justanothergymapp.ui.components.GymListRow
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymSectionDivider
import at.leonhorner.justanothergymapp.ui.components.GymSegmentedSelector
import at.leonhorner.justanothergymapp.ui.health.HealthSettingsSheet
import at.leonhorner.justanothergymapp.ui.training.WorkoutHistorySheet
import java.io.File
import java.io.InputStream
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@StringRes
private fun workoutColumnTitle(column: WorkoutColumn): Int =
    when (column) {
        WorkoutColumn.None -> R.string.workout_column_none
        WorkoutColumn.Rir -> R.string.workout_column_rir
        WorkoutColumn.TenRM -> R.string.workout_column_10rm
    }

@StringRes
private fun workoutColumnHint(column: WorkoutColumn): Int =
    when (column) {
        WorkoutColumn.None -> R.string.workout_column_none_hint
        WorkoutColumn.Rir -> R.string.workout_column_rir_hint
        WorkoutColumn.TenRM -> R.string.workout_column_10rm_hint
    }

@Composable
fun SettingsScreen(
    store: GymStore,
    preferences: AppPreferences,
    health: HealthSync? = null,
    openBackupImportTrigger: Boolean = false,
    onConsumeBackupImportTrigger: () -> Unit = {},
) {
    val state by store.state.collectAsState()
    val prefState by preferences.state.collectAsState()
    val context = LocalContext.current
    val resources = LocalResources.current
    val snackbarHostState = remember { SnackbarHostState() }
    val scope = rememberCoroutineScope()

    var showGymsSheet by remember { mutableStateOf(false) }
    var showBodyWeightDialog by remember { mutableStateOf(false) }
    var showHealthSheet by remember { mutableStateOf(false) }
    var showWorkoutsSheet by remember { mutableStateOf(false) }
    var backupPreview by remember { mutableStateOf<PendingBackupImport?>(null) }
    var showBackupSheet by remember { mutableStateOf(false) }
    var isReadingBackup by remember { mutableStateOf(false) }
    var backupError by remember { mutableStateOf<String?>(null) }
    var showDeleteWorkoutsDialog by remember { mutableStateOf(false) }
    var showDeletePlansDialog by remember { mutableStateOf(false) }
    val backupDateFormatter = remember {
        DateTimeFormatter.ofLocalizedDateTime(FormatStyle.MEDIUM, FormatStyle.SHORT)
            .withZone(ZoneId.systemDefault())
    }
    var showDeleteAllDialog by remember { mutableStateOf(false) }
    val appVersion = remember {
        val info = context.packageManager.getPackageInfo(context.packageName, 0)
        "${info.versionName} (${info.longVersionCode})"
    }

    val importBackupLauncher =
        rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
            if (uri != null) {
                scope.launch {
                    isReadingBackup = true
                    try {
                        backupPreview = readBackup(context, store, uri)
                    } catch (e: CancellationException) {
                        throw e
                    } catch (e: Exception) {
                        importDirectory(context).deleteRecursively()
                        backupError = mediaBackupProblem(context, e)
                    }
                    isReadingBackup = false
                }
            }
        }

    LaunchedEffect(openBackupImportTrigger) {
        if (openBackupImportTrigger) {
            importBackupLauncher.launch(arrayOf("application/json", "*/*"))
            onConsumeBackupImportTrigger()
        }
    }

    val hasAnyData =
        state.snapshot.sessions.isNotEmpty() ||
            state.snapshot.plans.isNotEmpty() ||
            state.snapshot.exercises.isNotEmpty() ||
            state.snapshot.variants.isNotEmpty() ||
            state.snapshot.gyms.isNotEmpty() ||
            state.snapshot.bodyWeights.isNotEmpty()

    Scaffold(
        // The surrounding screen already keeps the content clear of the system bars.
        contentWindowInsets = WindowInsets(0),
        containerColor = Color.Transparent,
        snackbarHost = { SnackbarHost(snackbarHostState) },
    ) { innerPadding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize().padding(innerPadding),
            contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            // Training
            item {
                GymSectionCard(
                    header = stringResource(R.string.settings_section_training),
                    contentPadding = PaddingValues(0.dp),
                ) {
                    Column(modifier = Modifier.padding(16.dp)) {
                        Text(
                            stringResource(R.string.settings_default_weight_unit),
                            style = MaterialTheme.typography.bodyLarge,
                        )
                        Spacer(Modifier.height(10.dp))
                        GymSegmentedSelector(
                            options = WeightUnit.entries,
                            selected = state.weightUnit,
                            labelFor = { it.rawValue },
                            onSelect = store::setWeightUnit,
                        )
                        Text(
                            text = stringResource(R.string.settings_weight_unit_hint),
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.padding(top = 8.dp),
                        )
                    }
                    SettingsDivider()
                    SettingsSwitchRow(
                        icon = Icons.AutoMirrored.Filled.TrendingUp,
                        label = stringResource(R.string.settings_suggest_weights),
                        hint = stringResource(R.string.settings_suggest_weights_hint),
                        isOn = state.suggestsWeights,
                        onToggle = store::setSuggestsWeights,
                    )
                    if (state.suggestsWeights) {
                        SettingsDivider()
                        SettingsSwitchRow(
                            icon = Icons.Filled.FitnessCenter,
                            label = stringResource(R.string.settings_heavier_start),
                            hint = stringResource(R.string.settings_heavier_start_hint),
                            isOn = state.progressionOptions.startsAtBestSet,
                            onToggle = store::setStartsAtBestSet,
                        )
                    }
                    SettingsDivider()
                    Column(modifier = Modifier.padding(16.dp)) {
                        Text(
                            stringResource(R.string.settings_workout_column),
                            style = MaterialTheme.typography.bodyLarge,
                        )
                        Spacer(Modifier.height(10.dp))
                        GymSegmentedSelector(
                            options = WorkoutColumn.entries,
                            selected = state.workoutColumn,
                            labelFor = { resources.getString(workoutColumnTitle(it)) },
                            onSelect = store::setWorkoutColumn,
                        )
                        Text(
                            text = stringResource(workoutColumnHint(state.workoutColumn)),
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.padding(top = 8.dp),
                        )
                    }
                    SettingsDivider()
                    RestNotificationRows(
                        settings = prefState.restNotification,
                        hasExplained = state.hasRequestedNotificationPermission,
                        onChange = preferences::setRestNotification,
                    )
                    SettingsDivider()
                    SettingsSwitchRow(
                        icon = Icons.Filled.MonitorWeight,
                        label = stringResource(R.string.body_weight_setting),
                        hint = stringResource(R.string.body_weight_setting_hint),
                        isOn = prefState.tracksBodyWeight,
                        onToggle = { isOn ->
                            when {
                                isOn -> preferences.setTracksBodyWeight(true)
                                state.snapshot.bodyWeights.isEmpty() &&
                                    health?.hasRecords(HealthFeature.WRITE_BODY_WEIGHT) != true ->
                                    turnOffBodyWeight(preferences, health)
                                else -> showBodyWeightDialog = true
                            }
                        },
                    )
                    SettingsDivider()
                    SettingsActionRow(
                        icon = Icons.Filled.LocationOn,
                        label = stringResource(R.string.settings_gyms),
                        trailing = "${state.snapshot.gyms.size}",
                        onClick = { showGymsSheet = true },
                    )
                }
            }

            if (health != null) {
                item {
                    GymSectionCard(contentPadding = PaddingValues(0.dp)) {
                        SettingsActionRow(
                            icon = Icons.Filled.Favorite,
                            label = stringResource(R.string.health_title),
                            onClick = { showHealthSheet = true },
                        )
                    }
                }
            }

            // Appearance & Language
            item {
                GymSectionCard(
                    header = stringResource(R.string.settings_section_appearance_language)
                ) {
                    Text(
                        text = stringResource(R.string.settings_appearance),
                        style = MaterialTheme.typography.bodyLarge,
                    )
                    Spacer(Modifier.height(8.dp))
                    GymSegmentedSelector(
                        options = AppAppearance.entries,
                        selected = prefState.appearance,
                        labelFor = {
                            when (it) {
                                AppAppearance.SYSTEM ->
                                    resources.getString(R.string.settings_system)
                                AppAppearance.LIGHT -> resources.getString(R.string.settings_light)
                                AppAppearance.DARK -> resources.getString(R.string.settings_dark)
                            }
                        },
                        onSelect = { preferences.setAppearance(it) },
                    )
                    Spacer(Modifier.height(20.dp))
                    Text(
                        text = stringResource(R.string.settings_language),
                        style = MaterialTheme.typography.bodyLarge,
                    )
                    Spacer(Modifier.height(8.dp))
                    GymSegmentedSelector(
                        options = AppLanguage.entries,
                        selected = prefState.language,
                        labelFor = {
                            when (it) {
                                AppLanguage.SYSTEM -> resources.getString(R.string.settings_system)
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
                // States what a backup made now would add. It is shown where the backup is made and
                // nowhere
                // else, so that it informs without reminding.
                val notInBackup =
                    BackupStatus.workoutsNotInBackup(
                        state.snapshot.sessions,
                        prefState.lastBackupAt,
                    )
                GymSectionCard(
                    header = stringResource(R.string.settings_section_backup),
                    contentPadding = PaddingValues(0.dp),
                ) {
                    SettingsActionRow(
                        icon = Icons.Filled.History,
                        label = stringResource(R.string.settings_manage_workouts),
                        trailing = "${state.snapshot.sessions.size}",
                        onClick = { showWorkoutsSheet = true },
                    )
                    SettingsDivider()
                    SettingsActionRow(
                        icon = Icons.Filled.FileUpload,
                        label = stringResource(R.string.media_backup_create),
                        subtitle =
                            listOfNotNull(
                                    prefState.lastBackupAt?.let {
                                        stringResource(
                                            R.string.settings_last_backup,
                                            backupDateFormatter.format(it),
                                        )
                                    } ?: stringResource(R.string.settings_last_backup_none),
                                    if (notInBackup > 0) {
                                        pluralStringResource(
                                            R.plurals.settings_not_in_backup,
                                            notInBackup,
                                            notInBackup,
                                        )
                                    } else {
                                        null
                                    },
                                )
                                .joinToString("\n"),
                        onClick = { showBackupSheet = true },
                    )
                    SettingsDivider()
                    SettingsActionRow(
                        icon = Icons.Filled.FileDownload,
                        label = stringResource(R.string.settings_import_backup),
                        subtitle =
                            if (isReadingBackup) stringResource(R.string.settings_reading_backup)
                            else null,
                        enabled = !isReadingBackup,
                        onClick = {
                            importBackupLauncher.launch(arrayOf("application/json", "*/*"))
                        },
                    )
                }
            }

            // Delete data
            item {
                GymSectionCard(
                    header = stringResource(R.string.settings_section_delete),
                    contentPadding = PaddingValues(0.dp),
                ) {
                    SettingsActionRow(
                        icon = Icons.Filled.Delete,
                        label = stringResource(R.string.settings_delete_workouts),
                        isDestructive = true,
                        enabled = state.snapshot.sessions.isNotEmpty(),
                        onClick = { showDeleteWorkoutsDialog = true },
                    )
                    SettingsDivider()
                    SettingsActionRow(
                        icon = Icons.Filled.Delete,
                        label = stringResource(R.string.settings_delete_plans),
                        isDestructive = true,
                        enabled = state.snapshot.plans.isNotEmpty(),
                        onClick = { showDeletePlansDialog = true },
                    )
                    SettingsDivider()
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

            // About
            item {
                GymSectionCard(
                    header = stringResource(R.string.settings_section_about),
                    contentPadding = PaddingValues(0.dp),
                ) {
                    GymListRow(
                        title = stringResource(R.string.settings_version),
                        trailing = {
                            Text(
                                text = appVersion,
                                style = MaterialTheme.typography.bodyMedium,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        },
                    )
                }
            }
        }
    }

    if (showGymsSheet) {
        GymsManagementSheet(store = store, onDismiss = { showGymsSheet = false })
    }

    if (showBodyWeightDialog) {
        TurnOffBodyWeightDialog(
            hasEntries = state.snapshot.bodyWeights.isNotEmpty(),
            canDeleteHealthRecords = health?.hasRecords(HealthFeature.WRITE_BODY_WEIGHT) == true,
            onConfirm = { deletesEntries, deletesHealthRecords ->
                turnOffBodyWeight(preferences, health, deletesHealthRecords)
                if (deletesEntries) store.deleteAllBodyWeights()
                showBodyWeightDialog = false
            },
            onDismiss = { showBodyWeightDialog = false },
        )
    }

    if (showHealthSheet && health != null) {
        HealthSettingsSheet(
            health,
            state.snapshot.bodyWeights.isNotEmpty(),
            onDismiss = { showHealthSheet = false },
        )
    }

    if (showWorkoutsSheet) {
        WorkoutHistorySheet(store = store, onDismiss = { showWorkoutsSheet = false })
    }

    if (showBackupSheet) {
        BackupSheet(
            store = store,
            preferences = preferences,
            onDismiss = { showBackupSheet = false },
        )
    }

    backupPreview?.let { pending ->
        BackupImportPreviewSheet(
            preview = pending.preview,
            media = pending.media,
            onConfirm = {
                // A failed import is reported by the store.
                if (store.importBackup(pending.preview.document.snapshot, pending.media) != null) {
                    store.localizeStandardExercises(useGerman = AppFormatting.isGermanLocale())
                    scope.launch {
                        snackbarHostState.showSnackbar(
                            resources.getString(R.string.settings_backup_imported)
                        )
                    }
                }
                importDirectory(context).deleteRecursively()
                backupPreview = null
            },
            onDismiss = {
                importDirectory(context).deleteRecursively()
                backupPreview = null
            },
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
                scope.launch {
                    snackbarHostState.showSnackbar(
                        resources.getString(R.string.settings_deleted_workouts)
                    )
                }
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
                scope.launch {
                    snackbarHostState.showSnackbar(
                        resources.getString(R.string.settings_deleted_plans)
                    )
                }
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
                scope.launch {
                    snackbarHostState.showSnackbar(
                        resources.getString(R.string.settings_deleted_all)
                    )
                }
            },
            onDismiss = { showDeleteAllDialog = false },
        )
    }
}

@Composable
internal fun SettingsDivider() = GymSectionDivider(inset = 64.dp, verticalPadding = 0.dp)

/** A backup that was read and waits for the confirmation of the user. */
private class PendingBackupImport(val preview: BackupMergePreview, val media: UnpackedMediaBackup?)

private fun importDirectory(context: Context): File = File(context.cacheDir, "media-import")

/** Reads both kinds of backup. An archive is copied first, because reading it needs a file. */
private suspend fun readBackup(context: Context, store: GymStore, uri: Uri): PendingBackupImport {
    fun open(): InputStream =
        context.contentResolver.openInputStream(uri) ?: error("Could not read file.")
    val isArchive =
        withContext(Dispatchers.IO) {
            open().use {
                MediaBackup.isArchive(byteArrayOf(it.read().toByte(), it.read().toByte()))
            }
        }
    if (!isArchive) {
        val raw =
            withContext(Dispatchers.IO) { open().use { it.readBytes().toString(Charsets.UTF_8) } }
        return PendingBackupImport(store.previewBackup(raw), null)
    }
    val directory = importDirectory(context)
    val archive = File(directory, "archive.zip")
    withContext(Dispatchers.IO) {
        directory.deleteRecursively()
        directory.mkdirs()
        open().use { input -> archive.outputStream().use { input.copyTo(it) } }
    }
    val media = MediaBackupArchive.unpack(archive, store.storedMediaIds, File(directory, "files"))
    archive.delete()
    return PendingBackupImport(store.previewBackup(media.document), media)
}

@Composable
internal fun SettingsSwitchRow(
    icon: ImageVector,
    label: String,
    hint: String,
    isOn: Boolean,
    onToggle: (Boolean) -> Unit,
) {
    Row(
        modifier =
            Modifier.fillMaxWidth()
                .toggleable(value = isOn, role = Role.Switch, onValueChange = onToggle)
                .heightIn(min = 56.dp)
                .padding(horizontal = 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        GymIconBadge(icon)
        Column(modifier = Modifier.weight(1f)) {
            // Long German words do not fit next to the switch in large text.
            Text(label, style = MaterialTheme.typography.bodyLarge.copy(hyphens = Hyphens.Auto))
            Text(
                text = hint,
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        Switch(checked = isOn, onCheckedChange = null)
    }
}

@Composable
internal fun SettingsActionRow(
    label: String,
    icon: ImageVector,
    subtitle: String? = null,
    trailing: String? = null,
    isDestructive: Boolean = false,
    enabled: Boolean = true,
    onClick: () -> Unit,
) {
    val colors = MaterialTheme.colorScheme
    val disabledColor = colors.onSurfaceVariant.copy(alpha = 0.45f)
    GymListRow(
        title = label,
        subtitle = subtitle,
        titleColor =
            when {
                !enabled -> disabledColor
                isDestructive -> colors.error
                else -> colors.onSurface
            },
        enabled = enabled,
        onClick = onClick,
        leading = {
            GymIconBadge(
                icon = icon,
                containerColor =
                    when {
                        !enabled -> colors.surfaceVariant
                        isDestructive -> colors.errorContainer
                        else -> colors.primaryContainer
                    },
                contentColor =
                    when {
                        !enabled -> disabledColor
                        isDestructive -> colors.onErrorContainer
                        else -> colors.primary
                    },
            )
        },
        trailing = {
            if (trailing != null) {
                Text(
                    trailing,
                    style = MaterialTheme.typography.bodyMedium,
                    color = colors.onSurfaceVariant,
                )
                GymChevron()
            }
        },
    )
}
