package at.leonhorner.justanothergymapp.ui.settings

import android.content.Context
import android.text.format.Formatter
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.export.MediaBackupException
import at.leonhorner.justanothergymapp.data.AppPreferences
import at.leonhorner.justanothergymapp.data.BackupSharing
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.MediaBackupArchive
import at.leonhorner.justanothergymapp.data.MediaBackupOptions
import at.leonhorner.justanothergymapp.data.MediaConverter
import at.leonhorner.justanothergymapp.ui.components.GymFullScreenSheet
import at.leonhorner.justanothergymapp.ui.components.GymOutlinedButton
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymSegmentedSelector
import java.io.File
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private enum class BackupContent(val label: Int, val mimeType: String) {
    DATA(R.string.backup_content_data, "application/json"),
    WITH_MEDIA(R.string.backup_content_media, "application/zip"),
}

/**
 * Creates a backup of the data, with or without photos and videos, which can then be saved to a
 * file or shared.
 */
@Composable
fun BackupSheet(store: GymStore, preferences: AppPreferences, onDismiss: () -> Unit) {
    val context = LocalContext.current
    val resources = LocalResources.current
    val scope = rememberCoroutineScope()
    val media = remember { store.storedMediaFiles }
    var content by remember { mutableStateOf(BackupContent.DATA) }
    var options by remember { mutableStateOf(MediaBackupOptions()) }
    var isCreating by remember { mutableStateOf(false) }
    var progress by remember { mutableFloatStateOf(0f) }
    var archive by remember { mutableStateOf<File?>(null) }
    var isShared by remember { mutableStateOf(false) }
    var problem by remember { mutableStateOf<String?>(null) }

    // A shared file is still read by the other app. The next backup replaces it.
    DisposableEffect(Unit) {
        onDispose { if (!isShared) BackupSharing.createdDirectory(context).deleteRecursively() }
    }

    val saveLauncher =
        rememberLauncherForActivityResult(
            remember(content) { ActivityResultContracts.CreateDocument(content.mimeType) }
        ) { uri ->
            val source = archive
            if (uri != null && source != null) {
                scope.launch {
                    isCreating = true
                    runCatching {
                        withContext(Dispatchers.IO) {
                            val output =
                                context.contentResolver.openOutputStream(uri)
                                    ?: error("Could not write file.")
                            output.use { target -> source.inputStream().use { it.copyTo(target) } }
                        }
                    }
                        .onSuccess {
                            preferences.setLastBackup(store.now())
                            onDismiss()
                        }
                        .onFailure { problem = mediaBackupProblem(context, it) }
                    isCreating = false
                }
            }
        }

    GymFullScreenSheet(
        title = stringResource(R.string.media_backup_create),
        onDismiss = onDismiss,
        closeLabel = stringResource(R.string.common_cancel),
    ) { padding ->
        Column(
            modifier =
                Modifier.padding(padding).verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            GymSegmentedSelector(
                options = BackupContent.entries,
                selected = content,
                labelFor = { resources.getString(it.label) },
                onSelect = {
                    if (!isCreating && it != content) {
                        content = it
                        archive = null
                        problem = null
                    }
                },
            )
            if (content == BackupContent.DATA) {
                Text(
                    stringResource(R.string.backup_content_data_hint),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            } else {
                GymSectionCard(footer = stringResource(R.string.media_backup_content)) {
                    Text(
                        stringResource(R.string.media_backup_count, media.size),
                        style = MaterialTheme.typography.bodyLarge,
                    )
                    Text(
                        stringResource(
                            R.string.media_backup_size,
                            Formatter.formatShortFileSize(
                                context,
                                media.sumOf { it.file.length() },
                            ),
                        ),
                        style = MaterialTheme.typography.bodyMedium,
                    )
                }
                OptionRow(
                    label = stringResource(R.string.media_backup_reduce),
                    hint = stringResource(R.string.media_backup_reduce_hint),
                    isOn = options.reducesVideos,
                    isEnabled = !isCreating,
                    onChange = {
                        options = options.copy(reducesVideos = it)
                        archive = null
                    },
                )
                OptionRow(
                    label = stringResource(R.string.media_backup_convert),
                    hint = stringResource(R.string.media_backup_convert_hint),
                    isOn = options.convertsFormats,
                    isEnabled = !isCreating,
                    onChange = {
                        options = options.copy(convertsFormats = it)
                        archive = null
                    },
                )
            }
            problem?.let {
                Text(
                    text = it,
                    color = MaterialTheme.colorScheme.error,
                    modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
                )
            }
            val created = archive
            if (isCreating) {
                Text(stringResource(R.string.media_backup_creating))
                LinearProgressIndicator(progress = { progress }, modifier = Modifier.fillMaxWidth())
            } else if (created == null) {
                Button(
                    modifier = Modifier.fillMaxWidth(),
                    onClick = {
                        scope.launch {
                            isCreating = true
                            problem = null
                            progress = 0f
                            val converter = MediaConverter(context.applicationContext)
                            try {
                                archive =
                                    if (content == BackupContent.DATA) {
                                        createDataBackup(context, store)
                                    } else {
                                        MediaBackupArchive.create(
                                            document = store.exportBackupJson(),
                                            media = media,
                                            directory = BackupSharing.createdDirectory(context),
                                            name = MediaBackupArchive.fileName(store.now()),
                                            convert = { file, directory ->
                                                converter.copy(file, options, directory)
                                            },
                                            onProgress = { progress = it },
                                        )
                                    }
                            } catch (e: CancellationException) {
                                throw e
                            } catch (e: Exception) {
                                problem = mediaBackupProblem(context, e)
                            }
                            isCreating = false
                        }
                    },
                ) {
                    Text(stringResource(R.string.media_backup_create))
                }
            } else {
                Text(
                    text =
                        stringResource(
                            R.string.media_backup_ready,
                            Formatter.formatShortFileSize(context, created.length()),
                        ),
                    modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
                )
                Button(
                    modifier = Modifier.fillMaxWidth(),
                    onClick = { saveLauncher.launch(created.name) },
                ) {
                    Text(stringResource(R.string.media_backup_save))
                }
                GymOutlinedButton(
                    modifier = Modifier.fillMaxWidth(),
                    onClick = {
                        runCatching {
                            context.startActivity(
                                BackupSharing.chooser(context, created, content.mimeType)
                            )
                        }
                            .onSuccess { isShared = true }
                            .onFailure { problem = mediaBackupProblem(context, it) }
                    },
                ) {
                    Text(stringResource(R.string.media_backup_share))
                }
            }
        }
    }
}

private suspend fun createDataBackup(context: Context, store: GymStore): File =
    withContext(Dispatchers.IO) {
        BackupSharing.writeFile(
            BackupSharing.createdDirectory(context),
            BackupSharing.fileName(store.now()),
            store.exportBackupJson(),
        )
    }

@Composable
private fun OptionRow(
    label: String,
    hint: String,
    isOn: Boolean,
    isEnabled: Boolean,
    onChange: (Boolean) -> Unit,
) {
    GymSectionCard(footer = hint, contentPadding = PaddingValues(0.dp)) {
        Row(
            modifier =
                Modifier.fillMaxWidth()
                    .toggleable(
                        value = isOn,
                        enabled = isEnabled,
                        role = Role.Switch,
                        onValueChange = onChange,
                    )
                    .heightIn(min = 56.dp)
                    .padding(horizontal = 16.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text(label, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
            Switch(checked = isOn, onCheckedChange = null, enabled = isEnabled)
        }
    }
}

/** What went wrong with a backup, in the language of the app. */
fun mediaBackupProblem(context: Context, error: Throwable): String =
    when (error) {
        is MediaBackupException.TooLarge -> context.getString(R.string.media_backup_too_large)
        is MediaBackupException.Unsupported -> context.getString(R.string.media_backup_unsupported)
        is MediaBackupException.UnsupportedVersion -> context.getString(R.string.media_backup_newer)
        is MediaBackupException.Damaged,
        is MediaBackupException.Incomplete -> context.getString(R.string.media_backup_damaged)
        else -> error.message ?: context.getString(R.string.settings_backup_error)
    }
