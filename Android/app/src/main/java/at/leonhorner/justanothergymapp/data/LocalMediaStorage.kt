package at.leonhorner.justanothergymapp.data

import at.leonhorner.justanothergymapp.core.export.MediaBackupFile
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.util.UUID

/** Stores and loads user-selected exercise photos/videos strictly on-device. */
class LocalMediaStorage(private val baseDir: File) {
    private val mediaDir: File
        get() =
            File(baseDir, "VariantMedia").also { dir ->
                if (!dir.exists()) dir.mkdirs()
            }

    /**
     * Stores a copy of [content] without loading it into memory, because a video can be large.
     * Nothing is left behind when that fails.
     */
    fun save(content: InputStream, fileExtension: String): String {
        val ext = fileExtension.trim().trimStart('.').ifEmpty { "jpg" }
        val filename = "${UUID.randomUUID()}.$ext"
        val tmp = File(mediaDir, "$filename.tmp")
        try {
            val size = tmp.outputStream().use { content.copyTo(it) }
            if (size == 0L) throw IOException("The file is empty")
            if (!tmp.renameTo(File(mediaDir, filename))) throw IOException("Could not store")
        } finally {
            tmp.delete()
        }
        return filename
    }

    /**
     * Moves an imported file from [directory] to the other media. Returns its name, or `null` when
     * that failed.
     */
    fun adopt(file: MediaBackupFile, directory: File): String? {
        val filename = filename(file)
        val target = File(mediaDir, filename)
        return filename.takeIf { target.exists() || File(directory, filename).renameTo(target) }
    }

    fun fileFor(filename: String): File? {
        if (filename.isBlank() || filename.contains('/') || filename.contains('\\')) return null
        val file = File(mediaDir, filename)
        return if (file.exists()) file else null
    }

    fun delete(filename: String) {
        fileFor(filename)?.delete()
    }

    fun deleteAll() {
        val dir = File(baseDir, "VariantMedia")
        if (!dir.exists()) return
        dir.listFiles()?.forEach { it.delete() }
    }

    companion object {
        /**
         * Name of an imported file. It keeps the id, so that another import recognizes the file.
         */
        fun filename(file: MediaBackupFile): String = "${file.id}.${file.fileExtension}"

        private val videoExtensions =
            setOf("mp4", "mov", "qt", "m4v", "3gp", "3gpp", "3g2", "webm", "mkv", "avi")

        /** Also knows the formats of the iPhone, whose files arrive with a backup. */
        fun isVideo(filename: String): Boolean =
            filename.substringAfterLast('.', "").lowercase() in videoExtensions

        /** The extension for a picked file of the given MIME type. */
        fun fileExtension(mimeType: String?): String =
            when (mimeType?.lowercase()) {
                "image/png" -> "png"
                "image/gif" -> "gif"
                "image/webp" -> "webp"
                "image/heic" -> "heic"
                "image/heif" -> "heif"
                "image/avif" -> "avif"
                "video/quicktime" -> "mov"
                "video/3gpp" -> "3gp"
                "video/webm" -> "webm"
                "video/x-matroska" -> "mkv"
                else -> if (mimeType?.startsWith("video/", true) == true) "mp4" else "jpg"
            }
    }
}
