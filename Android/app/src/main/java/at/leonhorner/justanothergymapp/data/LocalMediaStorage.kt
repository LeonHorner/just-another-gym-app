package at.leonhorner.justanothergymapp.data

import java.io.File
import java.util.UUID

/** Stores and loads user-selected exercise photos/videos strictly on-device. */
class LocalMediaStorage(private val baseDir: File) {
    private val mediaDir: File
        get() = File(baseDir, "VariantMedia").also { dir ->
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
}
