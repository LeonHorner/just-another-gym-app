package at.leonhorner.justanothergymapp.data

import at.leonhorner.justanothergymapp.core.export.MediaBackup
import at.leonhorner.justanothergymapp.core.export.MediaBackupFile
import at.leonhorner.justanothergymapp.core.model.ImageCrop
import java.io.File
import java.io.InputStream
import java.time.Instant
import java.util.UUID
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.job
import kotlinx.coroutines.withContext

/** A photo or video on the device, with the variant it belongs to. */
data class StoredMediaFile(
    val variantId: UUID,
    val file: File,
    /** Set for the main image of the variant. */
    val mainImage: ImageCrop? = null,
)

/**
 * The checked content of a backup with photos and videos that waits for the confirmation of the
 * user.
 */
class UnpackedMediaBackup(
    val document: String,
    /** The files in [directory], which are new on this device. */
    val files: List<MediaBackupFile>,
    /** Files that are on the device already. */
    val skippedCount: Int,
    val directory: File,
)

/** Creates and reads backups with photos and videos without loading a media file into memory. */
object MediaBackupArchive {
    fun fileName(now: Instant): String =
        BackupSharing.fileName(now).replace("-backup-", "-backup-media-").replace(".json", ".zip")

    /**
     * Writes [name] into [directory], which is emptied first. [convert] returns a copy of a file in
     * the given directory or `null` for the original. When this fails or is canceled, the directory
     * is gone again.
     */
    suspend fun create(
        document: String,
        media: List<StoredMediaFile>,
        directory: File,
        name: String,
        convert: suspend (File, File) -> File?,
        onProgress: (Float) -> Unit = {},
    ): File =
        withContext(Dispatchers.IO) {
            directory.deleteRecursively()
            var isComplete = false
            try {
                val copies = File(directory, "copies").apply { mkdirs() }
                val sources = mutableMapOf<UUID, File>()
                val files = media.mapIndexedNotNull { index, item ->
                    currentCoroutineContext().ensureActive()
                    val source = convert(item.file, copies) ?: item.file
                    onProgress((index + 1f) / media.size)
                    val id = MediaBackupFile.idOfStoredFile(item.file.name) ?: UUID.randomUUID()
                    MediaBackupFile.of(id, item.variantId, source.extension, item.mainImage)?.also {
                        sources[id] = source
                    }
                }
                val target = File(directory, name)
                val job = currentCoroutineContext().job
                target.outputStream().buffered().use { output ->
                    MediaBackup.write(
                        document,
                        files,
                        { CancellableInputStream(sources.getValue(it.id).inputStream(), job) },
                        output,
                    )
                }
                copies.deleteRecursively()
                isComplete = true
                target
            } finally {
                if (!isComplete) directory.deleteRecursively()
            }
        }

    /**
     * Unpacks the media of [archive] that is not on the device yet into [directory] and checks
     * every file. Nothing in the app changes until the result is imported.
     */
    suspend fun unpack(
        archive: File,
        existingIds: Set<UUID>,
        directory: File,
    ): UnpackedMediaBackup =
        withContext(Dispatchers.IO) {
            directory.deleteRecursively()
            var isComplete = false
            try {
                directory.mkdirs()
                MediaBackup.open(archive).use { backup ->
                    val files =
                        backup.filesToAdd(existingIds, backup.files.map { it.variantId }.toSet())
                    files.forEach { file ->
                        currentCoroutineContext().ensureActive()
                        File(directory, LocalMediaStorage.filename(file)).outputStream().use {
                            backup.copy(file, it)
                        }
                    }
                    isComplete = true
                    UnpackedMediaBackup(
                        backup.document,
                        files,
                        backup.files.size - files.size,
                        directory,
                    )
                }
            } finally {
                if (!isComplete) directory.deleteRecursively()
            }
        }

    /** Stops a long copy when the user cancels. */
    private class CancellableInputStream(private val input: InputStream, private val job: Job) :
        InputStream() {
        override fun read(): Int = input.read()

        override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
            job.ensureActive()
            return input.read(buffer, offset, length)
        }

        override fun close() = input.close()
    }
}
