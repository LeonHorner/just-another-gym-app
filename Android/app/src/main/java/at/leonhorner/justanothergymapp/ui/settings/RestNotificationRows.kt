package at.leonhorner.justanothergymapp.ui.settings

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.os.Build
import android.provider.Settings
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.Hyphens
import androidx.compose.ui.unit.dp
import androidx.core.app.NotificationManagerCompat
import androidx.lifecycle.compose.LifecycleResumeEffect
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.data.RestNotificationSettings
import at.leonhorner.justanothergymapp.data.RestNotificationSound
import at.leonhorner.justanothergymapp.ui.components.GymSegmentedSelector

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
    val resources = LocalResources.current
    var isAllowed by remember { mutableStateOf(context.allowsNotifications()) }
    // The permission can change in the system settings while the app is in the background.
    LifecycleResumeEffect(context) {
        isAllowed = context.allowsNotifications()
        onPauseOrDispose {}
    }

    SettingsSwitchRow(
        icon = Icons.Filled.Notifications,
        label = stringResource(R.string.settings_rest_notification),
        hint = stringResource(R.string.settings_rest_notification_hint),
        isOn = settings.isOn,
        onToggle = { onChange(settings.copy(isOn = it)) },
    )
    if (!settings.isOn) return
    SettingsDivider()
    Column(modifier = Modifier.padding(16.dp)) {
        Text(
            stringResource(R.string.settings_rest_notification_sound),
            style = MaterialTheme.typography.bodyLarge,
        )
        Spacer(Modifier.height(10.dp))
        GymSegmentedSelector(
            options = RestNotificationSound.entries,
            selected = settings.sound,
            labelFor = {
                when (it) {
                    RestNotificationSound.STANDARD ->
                        resources.getString(R.string.settings_rest_notification_standard)
                    RestNotificationSound.SILENT ->
                        resources.getString(R.string.settings_rest_notification_silent)
                }
            },
            onSelect = { onChange(settings.copy(sound = it)) },
        )
    }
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
