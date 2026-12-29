package at.leonhorner.justanothergymapp.data

import android.content.Context
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.provider.OpenableColumns
import androidx.core.content.FileProvider
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.util.UUID

/** An audio file of the user as the sound of the rest notification. */
data class CustomRestSound(
    /** Name of the copy in the app. Every import gets a new one. */
    val fileName: String,
    /** Name of the chosen file, without its extension. */
    val title: String,
)

/** Keeps one copy of an audio file, because the chosen one can be moved or deleted later. */
class CustomRestSounds(
    private val directory: File,
    private val isAudio: (File) -> Boolean = ::hasAudio,
) {
    /** Replaces the earlier copy, but only with a file that can be played. */
    fun import(name: String, input: InputStream): CustomRestSound {
        directory.mkdirs()
        // Android derives the type of the file from the extension.
        val extension = name.substringAfterLast('.', "").filter(Char::isLetterOrDigit)
        val copy = File(directory, "${UUID.randomUUID()}.${extension.ifEmpty { "audio" }}")
        try {
            copy.outputStream().use { input.copyTo(it) }
            if (!isAudio(copy)) throw IOException("The file has no audio.")
        } catch (e: IOException) {
            copy.delete()
            throw e
        }
        directory.listFiles()?.filter { it != copy }?.forEach { it.delete() }
        return CustomRestSound(copy.name, name.substringBeforeLast('.').ifBlank { name })
    }

    companion object {
        fun directory(context: Context) = File(context.filesDir, "rest-sounds")

        fun import(context: Context, uri: Uri): CustomRestSound {
            val resolver = context.contentResolver
            val name =
                resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
                    if (it.moveToFirst()) it.getString(0) else null
                } ?: uri.lastPathSegment ?: "audio"
            val input = resolver.openInputStream(uri) ?: throw IOException("Could not read file.")
            return input.use { CustomRestSounds(directory(context)).import(name, it) }
        }

        /** Address of the copy, or null if it is gone. */
        fun uri(context: Context, sound: CustomRestSound): Uri? {
            val file = File(directory(context), sound.fileName)
            if (!file.exists()) return null
            return FileProvider.getUriForFile(context, "${context.packageName}.files", file)
        }

        private fun hasAudio(file: File): Boolean {
            val retriever = MediaMetadataRetriever()
            return try {
                retriever.setDataSource(file.path)
                retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_HAS_AUDIO) == "yes"
            } catch (_: RuntimeException) {
                false
            } finally {
                retriever.release()
            }
        }
    }
}
