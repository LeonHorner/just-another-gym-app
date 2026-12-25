package at.leonhorner.justanothergymapp.data

import at.leonhorner.justanothergymapp.core.export.MediaBackupFile
import java.io.File
import java.util.UUID

/** Stores and loads user-selected exercise photos/videos strictly on-device. */
class LocalMediaStorage(private val baseDir: File) {
    private val mediaDir: File
        get() =
            File(baseDir, "VariantMedia").also { dir ->
                if (!dir.exists()) dir.mkdirs()
            }

    fun save(bytes: ByteArray, fileExtension: String): String {
        val ext = fileExtension.trim().trimStart('.').ifEmpty { "jpg" }
        val filename = "${UUID.randomUUID()}.$ext"
        val target = File(mediaDir, filename)
        val tmp = File(mediaDir, "$filename.tmp")
        tmp.writeBytes(bytes)
        if (!tmp.renameTo(target)) {
            target.writeBytes(bytes)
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
    }
}
