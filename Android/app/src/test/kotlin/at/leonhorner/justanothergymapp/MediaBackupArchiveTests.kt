package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.core.export.MediaBackupException
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.data.MediaBackupArchive
import at.leonhorner.justanothergymapp.data.MediaConverter
import at.leonhorner.justanothergymapp.data.StoredMediaFile
import java.io.File
import java.time.Instant
import java.util.UUID
import kotlinx.coroutines.runBlocking
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir
import org.junit.jupiter.params.ParameterizedTest
import org.junit.jupiter.params.provider.CsvSource

class MediaBackupArchiveTests {
    @TempDir lateinit var folder: File

    private val variantId = UUID.randomUUID()
    private val photoId = UUID.randomUUID()
    private val exportFolder
        get() = File(folder, "export")

    private val importFolder
        get() = File(folder, "import")

    private fun photo(): StoredMediaFile =
        StoredMediaFile(variantId, File(folder, "$photoId.heic").apply { writeText("a photo") })

    private fun create(
        media: StoredMediaFile,
        convert: suspend (File, File) -> File? = { _, _ -> null },
    ): File = runBlocking {
        MediaBackupArchive.create("{}", listOf(media), exportFolder, "backup.zip", convert)
    }

    @Test
    fun anExportedFileIsUnpackedWithItsContentIdAndVariant() = runBlocking {
        val result = MediaBackupArchive.unpack(create(photo()), emptySet(), importFolder)

        assertEquals("{}", result.document)
        assertEquals(listOf(photoId), result.files.map { it.id })
        assertEquals(listOf(variantId), result.files.map { it.variantId })
        assertEquals("a photo", File(importFolder, "$photoId.heic").readText())
        assertEquals(listOf("backup.zip"), exportFolder.list()?.toList())
    }

    @Test
    fun aConvertedCopyKeepsTheIdOfTheFile() = runBlocking {
        val archive =
            create(photo()) { _, directory ->
                File(directory, "copy.jpg").apply { writeText("smaller") }
            }

        MediaBackupArchive.unpack(archive, emptySet(), importFolder)

        assertEquals("smaller", File(importFolder, "$photoId.jpg").readText())
    }

    @Test
    fun aFileThatIsOnTheDeviceAlreadyIsNotUnpacked() = runBlocking {
        val result = MediaBackupArchive.unpack(create(photo()), setOf(photoId), importFolder)

        assertTrue(result.files.isEmpty())
        assertEquals(1, result.skippedCount)
    }

    @Test
    fun aDamagedFileIsReportedAndLeavesNothingBehind() {
        val archive = create(photo())
        val bytes = archive.readBytes()
        bytes[String(bytes, Charsets.ISO_8859_1).indexOf("a photo")] = 'X'.code.toByte()
        archive.writeBytes(bytes)

        assertThrows(MediaBackupException.Damaged::class.java) {
            runBlocking { MediaBackupArchive.unpack(archive, emptySet(), importFolder) }
        }
        assertFalse(importFolder.exists())
    }

    @Test
    fun anExportThatFailsLeavesNothingBehind() {
        assertThrows(Exception::class.java) {
            create(StoredMediaFile(variantId, File(folder, "$photoId.jpg")))
        }
        assertFalse(exportFolder.exists())
    }

    @ParameterizedTest
    @CsvSource(
        "1920, 1080, 720",
        "1080, 1920, 1280",
        "4000, 3000, 720",
        "1280, 720, -1",
        "640, 480, -1",
        "0, 0, -1",
    )
    fun aReducedVideoFits1280By720AndIsNeverEnlarged(width: Int, height: Int, expected: Int) {
        assertEquals(expected, MediaConverter.reducedHeight(width, height) ?: -1)
    }

    @Test
    fun importedMediaIsAttachedToItsVariantOnceAndMediaOfAnUnknownVariantIsLeftOut() = runBlocking {
        val exercise = Exercise(name = "Chest Press")
        val variant = Variant(id = variantId, exerciseId = exercise.id, equipment = "Machine")
        val snapshot = GymDataSnapshot(exercises = listOf(exercise), variants = listOf(variant))
        val other =
            StoredMediaFile(
                UUID.randomUUID(),
                File(folder, "${UUID.randomUUID()}.jpg").apply { writeText("other") },
            )
        val archive =
            MediaBackupArchive.create(
                "{}",
                listOf(photo(), other),
                exportFolder,
                "backup.zip",
                { _, _ -> null },
            )
        val data = File(folder, "data").apply { mkdirs() }
        val store =
            GymStore(
                GymLocalStorage(data),
                LocalMediaStorage(data),
                { Instant.parse("2026-12-24T10:00:00Z") },
            )

        val first =
            store.importBackup(
                snapshot,
                MediaBackupArchive.unpack(archive, store.storedMediaIds, importFolder),
            )
        val second =
            store.importBackup(
                snapshot,
                MediaBackupArchive.unpack(archive, store.storedMediaIds, importFolder),
            )

        assertEquals(1, first)
        assertEquals(0, second)
        assertEquals(listOf("a photo"), store.storedMediaFiles.map { it.file.readText() })
        assertEquals(setOf(photoId), store.storedMediaIds)
    }
}
