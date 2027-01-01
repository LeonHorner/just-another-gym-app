@file:UseSerializers(UuidSerializer::class)

package at.leonhorner.justanothergymapp.core.export

import at.leonhorner.justanothergymapp.core.model.ImageCrop
import at.leonhorner.justanothergymapp.core.model.UuidSerializer
import java.io.ByteArrayOutputStream
import java.io.Closeable
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.util.UUID
import java.util.zip.CRC32
import java.util.zip.ZipEntry
import java.util.zip.ZipException
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream
import kotlinx.serialization.Serializable
import kotlinx.serialization.UseSerializers
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/** Errors raised for a file that is no complete backup with photos and videos. */
sealed class MediaBackupException(message: String) : Exception(message) {
    /** The archive does not hold the backup, the list of media or a file from that list. */
    class Incomplete : MediaBackupException("The backup is incomplete.")

    /** The archive cannot be read, contradicts itself, or a checksum does not match. */
    class Damaged : MediaBackupException("The backup is damaged.")

    /** A valid archive that uses compression. */
    class Unsupported : MediaBackupException("The archive uses an unsupported format.")

    class UnsupportedVersion(val version: Int) :
        MediaBackupException("Unsupported media backup formatVersion: $version")

    class TooLarge : MediaBackupException("The backup is larger than 4 GB.")

    /** A file changed while it was added. */
    class ContentChanged : MediaBackupException("A file changed during the export.")
}

/** A photo or video of a variant, as listed in `media.json`. */
@Serializable
data class MediaBackupFile(
    /** Stays the same when the file is exported in another format, so an import recognizes it. */
    val id: UUID,
    val variantId: UUID,
    /** Lower case and without a dot. */
    val fileExtension: String,
    /** Set for the main image of the variant, with the part of it that is shown. */
    val mainImage: ImageCrop? = null,
) {
    /**
     * Place of the file in the archive. It follows from the id, so an archive cannot name another
     * place.
     */
    val path: String
        get() = "media/$id.$fileExtension"

    internal val isValid: Boolean
        get() = validExtension.matches(fileExtension)

    companion object {
        private val validExtension = Regex("[a-z0-9]{1,10}")

        /** Returns `null` when the extension could not be part of a file name on every device. */
        fun of(
            id: UUID,
            variantId: UUID,
            fileExtension: String,
            mainImage: ImageCrop? = null,
        ): MediaBackupFile? =
            MediaBackupFile(id, variantId, fileExtension.lowercase(), mainImage).takeIf {
                it.isValid
            }

        /** The id of a file that the app stored, which names its files `<id>.<extension>`. */
        fun idOfStoredFile(name: String): UUID? {
            val text = name.substringBefore('.')
            // `fromString` also accepts shorter texts.
            return runCatching { UUID.fromString(text) }
                .getOrNull()
                ?.takeIf { it.toString() == text.lowercase() }
        }
    }
}

@Serializable
private data class MediaManifest(val formatVersion: Int, val files: List<MediaBackupFile>)

/**
 * A backup with photos and videos: a ZIP archive with the backup, the list of media and the media
 * files, as described in `spec/media-backup.schema.json`.
 */
class MediaBackup
private constructor(
    private val archive: ZipFile,
    /** The backup as defined by `spec/export.schema.json`. */
    val document: String,
    val files: List<MediaBackupFile>,
) : Closeable {
    /** Size of a media file in bytes. */
    fun size(file: MediaBackupFile): Long = archive.getEntry(file.path)?.size ?: 0

    /**
     * Copies a media file to [output]. The copy must not be used before this returns, because the
     * checksum is checked at the end.
     */
    fun copy(file: MediaBackupFile, output: OutputStream) {
        val entry = archive.getEntry(file.path) ?: throw MediaBackupException.Incomplete()
        archive.copy(entry, output)
    }

    /**
     * The files that an import adds: those of a variant in [variantIds] whose id is not on the
     * device yet.
     */
    fun filesToAdd(existingIds: Set<UUID>, variantIds: Set<UUID>): List<MediaBackupFile> =
        files.filter {
            it.id !in existingIds && it.variantId in variantIds
        }

    override fun close() = archive.close()

    companion object {
        const val CURRENT_VERSION: Int = 1
        private const val DOCUMENT_NAME = "backup.json"
        private const val MANIFEST_NAME = "media.json"
        private const val MAXIMUM_SIZE = 0xFFFF_FFFFL
        private const val MAXIMUM_ENTRY_COUNT = 65_534
        private const val MAXIMUM_JSON_SIZE = 256L * 1024 * 1024

        private val json = Json {
            prettyPrint = true
            ignoreUnknownKeys = true
        }

        /** Whether a file that starts with [prefix] is an archive and not a JSON backup. */
        fun isArchive(prefix: ByteArray): Boolean =
            prefix.size >= 2 && prefix[0] == 0x50.toByte() && prefix[1] == 0x4B.toByte()

        /**
         * Writes a backup without loading a media file into memory. The files are stored without
         * compression, because photos and videos are already compressed. [open] is called twice for
         * each file, because its size and checksum come before its content. [output] is not closed.
         */
        fun write(
            document: String,
            media: List<MediaBackupFile>,
            open: (MediaBackupFile) -> InputStream,
            output: OutputStream,
        ) {
            val files = media.distinctBy { it.id }
            if (files.size + 2 > MAXIMUM_ENTRY_COUNT) throw MediaBackupException.TooLarge()
            val manifest =
                json.encodeToString(
                    MediaManifest.serializer(),
                    MediaManifest(CURRENT_VERSION, files),
                )
            val archive = ZipOutputStream(output)
            var total = 0L
            fun add(name: String, open: () -> InputStream) {
                val checksum = CRC32()
                val size =
                    open().use {
                        it.readChunks { chunk, count -> checksum.update(chunk, 0, count) }
                    }
                // The headers of a file need less than 200 bytes.
                total += size + 200
                if (total >= MAXIMUM_SIZE) throw MediaBackupException.TooLarge()
                val entry = ZipEntry(name)
                entry.method = ZipEntry.STORED
                entry.size = size
                entry.compressedSize = size
                entry.crc = checksum.value
                try {
                    archive.putNextEntry(entry)
                    open().use { it.readChunks { chunk, count -> archive.write(chunk, 0, count) } }
                    archive.closeEntry()
                } catch (_: ZipException) {
                    throw MediaBackupException.ContentChanged()
                }
            }
            add(DOCUMENT_NAME) { document.byteInputStream() }
            add(MANIFEST_NAME) { manifest.byteInputStream() }
            files.forEach { file -> add(file.path) { open(file) } }
            archive.finish()
        }

        /**
         * Opens a backup and reads its list of media. The media files are checked when they are
         * copied.
         */
        fun open(file: File): MediaBackup {
            val archive =
                try {
                    ZipFile(file)
                } catch (_: ZipException) {
                    throw MediaBackupException.Damaged()
                }
            try {
                check(archive, file.length())
                val manifest = manifest(archive.text(MANIFEST_NAME))
                val files = manifest.files.distinctBy { it.id }
                if (files.any { !it.isValid || archive.getEntry(it.path) == null })
                    throw MediaBackupException.Incomplete()
                return MediaBackup(archive, archive.text(DOCUMENT_NAME), files)
            } catch (e: Exception) {
                archive.close()
                throw e
            }
        }

        /** A forged archive cannot unpack to more than it holds. */
        private fun check(archive: ZipFile, length: Long) {
            val entries = archive.entries().toList()
            if (entries.any { it.method != ZipEntry.STORED })
                throw MediaBackupException.Unsupported()
            val isConsistent =
                entries.all { it.size >= 0 && it.size == it.compressedSize } &&
                    entries.sumOf { it.size } <= length &&
                    entries.distinctBy { it.name }.size == entries.size
            if (!isConsistent) throw MediaBackupException.Damaged()
        }

        private fun manifest(text: String): MediaManifest {
            val version =
                runCatching {
                    json
                        .parseToJsonElement(text)
                        .jsonObject["formatVersion"]
                        ?.jsonPrimitive
                        ?.intOrNull
                }
                    .getOrNull() ?: throw MediaBackupException.Incomplete()
            if (version != CURRENT_VERSION) throw MediaBackupException.UnsupportedVersion(version)
            return runCatching { json.decodeFromString(MediaManifest.serializer(), text) }
                .getOrElse { throw MediaBackupException.Incomplete() }
        }

        private fun ZipFile.text(name: String): String {
            val entry = getEntry(name) ?: throw MediaBackupException.Incomplete()
            if (entry.size > MAXIMUM_JSON_SIZE) throw MediaBackupException.TooLarge()
            val output = ByteArrayOutputStream()
            copy(entry, output)
            return output.toByteArray().toString(Charsets.UTF_8)
        }

        /** Java does not check the checksum of a file that is stored without compression. */
        private fun ZipFile.copy(entry: ZipEntry, output: OutputStream) {
            val checksum = CRC32()
            val input =
                try {
                    getInputStream(entry) ?: throw MediaBackupException.Damaged()
                } catch (_: IOException) {
                    throw MediaBackupException.Damaged()
                }
            val size = input.use {
                it.readChunks { chunk, count ->
                    checksum.update(chunk, 0, count)
                    output.write(chunk, 0, count)
                }
            }
            if (size != entry.size || checksum.value != entry.crc)
                throw MediaBackupException.Damaged()
        }

        private inline fun InputStream.readChunks(body: (ByteArray, Int) -> Unit): Long {
            val chunk = ByteArray(1 shl 16)
            var size = 0L
            while (true) {
                val count = read(chunk)
                if (count < 0) return size
                body(chunk, count)
                size += count
            }
        }
    }
}
