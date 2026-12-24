package at.leonhorner.justanothergymapp.data

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.core.content.FileProvider
import at.leonhorner.justanothergymapp.GymApplication
import java.io.File
import java.time.Instant
import java.time.ZoneId

/** Shares the backup as a file, because a text in an intent must not be larger than about 1 MB. */
object BackupSharing {
    fun fileName(now: Instant, zone: ZoneId = ZoneId.systemDefault()): String =
        "just-another-gym-app-backup-${now.atZone(zone).toLocalDate()}.json"

    /** Replaces the file of an earlier share, so that no copies pile up. */
    fun writeFile(directory: File, name: String, json: String): File {
        directory.deleteRecursively()
        directory.mkdirs()
        return File(directory, name).apply { writeText(json) }
    }

    fun chooser(context: Context, json: String, now: Instant): Intent {
        val file = writeFile(File(context.cacheDir, "backup"), fileName(now), json)
        return chooser(context, file, "application/json")
    }

    /** Directory for a backup with photos and videos, which other apps can read when it is shared. */
    fun mediaDirectory(context: Context): File = File(context.cacheDir, "backup/media")

    fun chooser(context: Context, file: File, mimeType: String): Intent {
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.files", file)
        val send = Intent(Intent.ACTION_SEND).apply {
            type = mimeType
            putExtra(Intent.EXTRA_STREAM, uri)
            putExtra(Intent.EXTRA_SUBJECT, file.name)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        val targetChosen = PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, BackupSharedReceiver::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        return Intent.createChooser(send, null, targetChosen.intentSender)
    }
}

/** Called once an app was chosen in the share sheet. A share sheet that was closed is not a backup. */
class BackupSharedReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val application = context.applicationContext as? GymApplication ?: return
        application.preferences.setLastBackup(application.store.now())
    }
}
