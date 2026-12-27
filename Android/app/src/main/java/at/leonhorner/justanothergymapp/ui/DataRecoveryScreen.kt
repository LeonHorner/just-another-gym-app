package at.leonhorner.justanothergymapp.ui

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.BackupSharing
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.ui.components.GymConfirmDialog
import at.leonhorner.justanothergymapp.ui.components.GymOutlinedButton

/**
 * Shown instead of the app while the stored data cannot be read. The data stays untouched: the user
 * can keep a copy of it, try again, or start empty, which moves the unreadable file aside.
 */
@Composable
fun DataRecoveryScreen(store: GymStore, failure: String) {
    val context = LocalContext.current
    val resources = LocalResources.current
    var showStartEmptyDialog by rememberSaveable { mutableStateOf(false) }
    var problem by rememberSaveable { mutableStateOf<String?>(null) }

    val saveCopyLauncher =
        rememberLauncherForActivityResult(
            ActivityResultContracts.CreateDocument("application/json")
        ) { uri ->
            val data = store.unreadableDataFile
            if (uri != null && data != null) {
                problem =
                    runCatching {
                        val output =
                            context.contentResolver.openOutputStream(uri)
                                ?: error("Could not write file.")
                        output.use { target -> data.inputStream().use { it.copyTo(target) } }
                    }
                        .exceptionOrNull()
                        ?.let { it.message ?: resources.getString(R.string.recovery_copy_failed) }
            }
        }

    Surface(modifier = Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
        Column(
            modifier =
                Modifier.safeDrawingPadding().verticalScroll(rememberScrollState()).padding(24.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Text(
                text = stringResource(R.string.recovery_title),
                style = MaterialTheme.typography.headlineSmall,
                modifier = Modifier.semantics { heading() },
            )
            Text(stringResource(R.string.recovery_body), style = MaterialTheme.typography.bodyLarge)
            Text(
                text = stringResource(R.string.recovery_details, failure),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            problem?.let { message ->
                Text(
                    text = message,
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.error,
                    modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
                )
            }
            Button(
                onClick = { saveCopyLauncher.launch(BackupSharing.UNREADABLE_DATA_FILE_NAME) },
                modifier = Modifier.fillMaxWidth(),
            ) {
                Text(stringResource(R.string.recovery_save_copy))
            }
            GymOutlinedButton(
                onClick = {
                    problem =
                        runCatching {
                            val data =
                                store.unreadableDataFile ?: error("The data file is missing.")
                            context.startActivity(
                                BackupSharing.unreadableDataChooser(context, data)
                            )
                        }
                            .exceptionOrNull()
                            ?.let {
                                it.message ?: resources.getString(R.string.recovery_copy_failed)
                            }
                },
                modifier = Modifier.fillMaxWidth(),
            ) {
                Text(stringResource(R.string.recovery_share_copy))
            }
            GymOutlinedButton(
                onClick = {
                    store.reload()
                    // After a successful load the app replaces this screen.
                    problem =
                        resources.getString(R.string.recovery_still_unreadable).takeIf {
                            store.state.value.loadFailure != null
                        }
                },
                modifier = Modifier.fillMaxWidth(),
            ) {
                Text(stringResource(R.string.recovery_retry))
            }
            TextButton(
                onClick = { showStartEmptyDialog = true },
                modifier = Modifier.fillMaxWidth(),
            ) {
                Text(
                    stringResource(R.string.recovery_start_empty),
                    color = MaterialTheme.colorScheme.error,
                )
            }
        }
    }

    if (showStartEmptyDialog) {
        GymConfirmDialog(
            title = stringResource(R.string.recovery_start_empty_title),
            message = stringResource(R.string.recovery_start_empty_message),
            confirmLabel = stringResource(R.string.recovery_start_empty_confirm),
            cancelLabel = stringResource(R.string.common_cancel),
            onConfirm = {
                showStartEmptyDialog = false
                store.startWithEmptyData()
                store.addStandardExercises(useGerman = AppFormatting.isGermanLocale())
            },
            onDismiss = { showStartEmptyDialog = false },
        )
    }
}
