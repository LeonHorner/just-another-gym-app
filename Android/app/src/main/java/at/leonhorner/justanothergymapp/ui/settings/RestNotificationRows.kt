package at.leonhorner.justanothergymapp.ui.settings

import android.app.Notification
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.media.Ringtone
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.MusicNote
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.Hyphens
import androidx.compose.ui.unit.dp
import androidx.core.app.NotificationManagerCompat
import androidx.lifecycle.compose.LifecycleResumeEffect
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.data.CustomRestSound
import at.leonhorner.justanothergymapp.data.CustomRestSounds
import at.leonhorner.justanothergymapp.data.RestNotificationSettings
import at.leonhorner.justanothergymapp.data.RestNotificationSound
import at.leonhorner.justanothergymapp.training.soundUri
import at.leonhorner.justanothergymapp.training.title
import at.leonhorner.justanothergymapp.ui.components.GymPickerRow
import java.io.IOException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * Settings rows for the alert at the end of a rest: on or off, its sound, and a hint when Android
 * blocks it. Before the app [hasExplained] the permission, a missing one is not worth a hint.
 */
@Composable
internal fun RestNotificationRows(
    settings: RestNotificationSettings,
    hasExplained: Boolean,
    onChange: (RestNotificationSettings) -> Unit,
) {
    val context = LocalContext.current
    val preview = remember { SoundPreview(context) }
    DisposableEffect(preview) { onDispose(preview::stop) }
    var isAllowed by remember { mutableStateOf(context.allowsNotifications()) }
    // The permission can change in the system settings while the app is in the background.
    LifecycleResumeEffect(context) {
        isAllowed = context.allowsNotifications()
        onPauseOrDispose {}
    }

    fun choose(changed: RestNotificationSettings) {
        onChange(changed)
        preview.play(changed)
    }

    val scope = rememberCoroutineScope()
    var isImporting by remember { mutableStateOf(false) }
    var importFailed by remember { mutableStateOf(false) }
    val currentSettings by rememberUpdatedState(settings)
    val picker =
        rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
            if (uri == null) return@rememberLauncherForActivityResult
            preview.stop()
            isImporting = true
            scope.launch {
                val sound = withContext(Dispatchers.IO) { importSound(context, uri) }
                isImporting = false
                if (sound == null) {
                    importFailed = true
                } else {
                    choose(
                        currentSettings.copy(
                            sound = RestNotificationSound.CUSTOM,
                            customSound = sound,
                        )
                    )
                }
            }
        }
    if (importFailed) ImportFailedDialog(onDismiss = { importFailed = false })

    SettingsSwitchRow(
        icon = Icons.Filled.Notifications,
        label = stringResource(R.string.settings_rest_notification),
        hint = stringResource(R.string.settings_rest_notification_hint),
        isOn = settings.isOn,
        onToggle = { onChange(settings.copy(isOn = it)) },
    )
    if (!settings.isOn) return
    SettingsDivider()
    GymPickerRow(
        label = stringResource(R.string.settings_rest_notification_sound),
        options = settings.sounds,
        selected = settings.sound,
        name = { settings.title(it, context) },
        onSelect = { choose(settings.copy(sound = it)) },
    )
    SettingsDivider()
    SettingsActionRow(
        icon = Icons.Filled.MusicNote,
        label = stringResource(R.string.settings_rest_notification_choose),
        subtitle = stringResource(R.string.settings_rest_notification_choose_hint),
        enabled = !isImporting,
        onClick = { picker.launch(arrayOf("audio/*")) },
    )
    // Before Android 13 notifications are allowed until the user turns them off.
    val canBeBlocked = hasExplained || Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU
    if (!isAllowed && canBeBlocked) {
        SettingsDivider()
        BlockedHint(onOpenSettings = { context.openNotificationSettings() })
    }
}

@Composable
private fun BlockedHint(onOpenSettings: () -> Unit) {
    Column(
        modifier =
            Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 14.dp, bottom = 6.dp)
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Icon(
                Icons.Filled.Warning,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.error,
            )
            Text(
                stringResource(R.string.settings_rest_notification_blocked),
                style = MaterialTheme.typography.bodyMedium.copy(hyphens = Hyphens.Auto),
            )
        }
        TextButton(onClick = onOpenSettings) {
            Text(stringResource(R.string.settings_rest_notification_open_settings))
        }
    }
}

/** The copy of the chosen file, or null if it cannot be used. The earlier one is then kept. */
private fun importSound(context: Context, uri: Uri): CustomRestSound? =
    try {
        CustomRestSounds.import(context, uri)
    } catch (_: IOException) {
        null
    } catch (_: SecurityException) {
        null
    }

@Composable
private fun ImportFailedDialog(onDismiss: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.settings_rest_notification_import_failed)) },
        text = { Text(stringResource(R.string.settings_rest_notification_import_failed_msg)) },
        confirmButton = {
            TextButton(onClick = onDismiss) { Text(stringResource(R.string.common_ok)) }
        },
    )
}

/** Plays the sound of an alert once, as loud as the alert itself. */
private class SoundPreview(private val context: Context) {
    private var ringtone: Ringtone? = null

    fun play(settings: RestNotificationSettings) {
        stop()
        val uri = settings.soundUri(context) ?: return
        ringtone =
            RingtoneManager.getRingtone(context, uri)?.apply {
                audioAttributes = Notification.AUDIO_ATTRIBUTES_DEFAULT
                play()
            }
    }

    fun stop() {
        ringtone?.stop()
        ringtone = null
    }
}

private fun Context.allowsNotifications() =
    NotificationManagerCompat.from(this).areNotificationsEnabled()

private fun Context.openNotificationSettings() {
    val intent =
        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
            .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
    try {
        startActivity(intent)
    } catch (_: ActivityNotFoundException) {
        // The text above still says what is missing.
    }
}
