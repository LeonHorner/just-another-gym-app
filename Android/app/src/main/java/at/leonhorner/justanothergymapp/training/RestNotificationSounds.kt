package at.leonhorner.justanothergymapp.training

import android.content.Context
import android.net.Uri
import android.provider.Settings
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.data.CustomRestSounds
import at.leonhorner.justanothergymapp.data.RestNotificationSettings
import at.leonhorner.justanothergymapp.data.RestNotificationSound

/** Name of a [sound] to choose. An own sound has the name of its file. */
fun RestNotificationSettings.title(sound: RestNotificationSound, context: Context): String =
    when (sound) {
        RestNotificationSound.STANDARD -> R.string.settings_rest_notification_standard
        RestNotificationSound.BELL -> R.string.settings_rest_notification_bell
        RestNotificationSound.GONG -> R.string.settings_rest_notification_gong
        RestNotificationSound.BOXING -> R.string.settings_rest_notification_boxing
        RestNotificationSound.WHISTLE -> R.string.settings_rest_notification_whistle
        RestNotificationSound.COUNTDOWN -> R.string.settings_rest_notification_countdown
        RestNotificationSound.SOFT -> R.string.settings_rest_notification_soft
        RestNotificationSound.SILENT -> R.string.settings_rest_notification_silent
        RestNotificationSound.CUSTOM -> null
    }?.let(context::getString)
        ?: customSound?.title
        ?: context.getString(R.string.settings_rest_notification_standard)

/** What to play, or null for silence. `tools/rest-sounds` makes the files of the app. */
fun RestNotificationSettings.soundUri(context: Context): Uri? =
    when (sound) {
        RestNotificationSound.STANDARD -> Settings.System.DEFAULT_NOTIFICATION_URI
        RestNotificationSound.BELL -> context.rawUri(R.raw.rest_bell)
        RestNotificationSound.GONG -> context.rawUri(R.raw.rest_gong)
        RestNotificationSound.BOXING -> context.rawUri(R.raw.rest_boxing)
        RestNotificationSound.WHISTLE -> context.rawUri(R.raw.rest_whistle)
        RestNotificationSound.COUNTDOWN -> context.rawUri(R.raw.rest_countdown)
        RestNotificationSound.SOFT -> context.rawUri(R.raw.rest_soft)
        RestNotificationSound.SILENT -> null
        RestNotificationSound.CUSTOM ->
            customSound?.let { CustomRestSounds.uri(context, it) }
                ?: Settings.System.DEFAULT_NOTIFICATION_URI
    }

/** Uses the name, because a channel keeps the address and the numeric id changes between builds. */
private fun Context.rawUri(id: Int): Uri =
    Uri.parse("android.resource://$packageName/raw/${resources.getResourceEntryName(id)}")
