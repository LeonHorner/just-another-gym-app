package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.export.BackupCodec
import at.leonhorner.justanothergymapp.core.export.MediaBackup
import at.leonhorner.justanothergymapp.core.export.MediaBackupException
import at.leonhorner.justanothergymapp.core.export.MediaBackupFile
import at.leonhorner.justanothergymapp.core.model.ImageCrop
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.UUID
import java.util.zip.CRC32
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir
import org.junit.jupiter.params.ParameterizedTest
import org.junit.jupiter.params.provider.CsvSource
import org.junit.jupiter.params.provider.ValueSource

class MediaBackupTests {
    @TempDir lateinit var folder: File

    private val variantId = UUID.fromString("33333333-3333-3333-3333-333333333333")
    private val photoId = UUID.fromString("aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa")
    private val videoId = UUID.fromString("bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb")

    private fun example(name: String): File = RepoPaths.file("spec/media-backup/$name")

    private fun MediaBackup.text(file: MediaBackupFile): String =
        ByteArrayOutputStream().also { copy(file, it) }.toString(Charsets.UTF_8.name())

    private fun manifest(fileExtension: String): String =
        """{"formatVersion":1,"files":[{"id":"$photoId","variantId":"$variantId","fileExtension":"$fileExtension"}]}"""

    private fun archive(manifest: String): File {
        val file = File(folder, "backup.zip")
        ZipOutputStream(file.outputStream()).use { zip ->
            for ((name, text) in listOf("backup.json" to "{}", "media.json" to manifest)) {
                val bytes = text.toByteArray()
                zip.putNextEntry(
                    ZipEntry(name).apply {
                        method = ZipEntry.STORED
                        size = bytes.size.toLong()
                        compressedSize = size
                        crc = CRC32().apply { update(bytes) }.value
                    }
                )
                zip.write(bytes)
                zip.closeEntry()
            }
        }
        return file
    }

    @ParameterizedTest
    @ValueSource(strings = ["stored.zip", "written-by-java.zip"])
    fun readsTheExampleArchivesOfTheSpecification(name: String) {
        MediaBackup.open(example(name)).use { backup ->
            assertEquals(
                listOf(variantId),
                BackupCodec.decode(backup.document).variants.map { it.id },
            )
            assertEquals(listOf(photoId, videoId), backup.files.map { it.id })
            assertEquals(listOf(variantId, variantId), backup.files.map { it.variantId })
            assertEquals(
                listOf("synthetic photo", "synthetic video"),
                backup.files.map { backup.text(it) },
            )
            assertEquals(listOf(15L, 15L), backup.files.map { backup.size(it) })
        }
    }

    @Test
    fun readsBackWhatWasWrittenWithAnIdThatIsListedTwiceOnce() {
        val photo = MediaBackupFile.of(photoId, variantId, "HEIC")!!
        val file = File(folder, "written.zip")
        file.outputStream().use { output ->
            MediaBackup.write("{}", listOf(photo, photo), { "a photo".byteInputStream() }, output)
        }

        MediaBackup.open(file).use { backup ->
            assertEquals("{}", backup.document)
            assertEquals(listOf(photo), backup.files)
            assertEquals("media/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa.heic", photo.path)
            assertEquals("a photo", backup.text(photo))
        }
    }

    @Test
    fun theMainImageAndItsCropAreReadBack() {
        val crop = ImageCrop(zoom = 2.0, centerX = 0.25, centerY = 0.75)
        val photo = MediaBackupFile.of(photoId, variantId, "jpg", mainImage = crop)!!
        val other = MediaBackupFile.of(videoId, variantId, "jpg")!!
        val file = File(folder, "written.zip")
        file.outputStream().use { output ->
            MediaBackup.write("{}", listOf(other, photo), { "a photo".byteInputStream() }, output)
        }

        MediaBackup.open(file).use { backup ->
            assertEquals(listOf(null, crop), backup.files.map { it.mainImage })
        }
    }

    @ParameterizedTest
    @ValueSource(strings = ["version 2", "version 10"])
    fun aFileThatChangesWhileItIsAddedStopsTheExport(second: String) {
        val photo = MediaBackupFile.of(photoId, variantId, "jpg")!!
        val versions = ArrayDeque(listOf("version 1", second))

        assertThrows(MediaBackupException.ContentChanged::class.java) {
            MediaBackup.write(
                "{}",
                listOf(photo),
                { ByteArrayInputStream(versions.removeAt(0).toByteArray()) },
                ByteArrayOutputStream(),
            )
        }
    }

    @Test
    fun aFileThatIsNoArchiveOrWasCutOffIsDamaged() {
        val bytes = example("stored.zip").readBytes()
        for (content in listOf(ByteArray(0), "{}".toByteArray(), bytes.copyOf(bytes.size - 30))) {
            val file = File(folder, "damaged.zip").apply { writeBytes(content) }
            assertThrows(MediaBackupException.Damaged::class.java) { MediaBackup.open(file) }
        }
    }

    @Test
    fun aCompressedArchiveIsUnsupported() {
        assertThrows(MediaBackupException.Unsupported::class.java) {
            MediaBackup.open(example("compressed.zip"))
        }
    }

    @Test
    fun aChangedByteInAFileIsFoundByItsChecksum() {
        val bytes = example("stored.zip").readBytes()
        val position = String(bytes, Charsets.ISO_8859_1).indexOf("synthetic photo")
        bytes[position] = 'X'.code.toByte()
        val file = File(folder, "changed.zip").apply { writeBytes(bytes) }

        MediaBackup.open(file).use { backup ->
            assertThrows(MediaBackupException.Damaged::class.java) { backup.text(backup.files[0]) }
        }
    }

    @Test
    fun anArchiveWithoutAListedFileAListOrAValidExtensionIsIncomplete() {
        for (text in listOf(manifest("jpg"), manifest("../x"), "[]")) {
            val file = archive(text)
            assertThrows(MediaBackupException.Incomplete::class.java) { MediaBackup.open(file) }
        }
    }

    @Test
    fun aNewerVersionIsReportedWithItsNumber() {
        val file = archive("""{"formatVersion":2,"files":"changed"}""")

        val error =
            assertThrows(MediaBackupException.UnsupportedVersion::class.java) {
                MediaBackup.open(file)
            }

        assertEquals(2, error.version)
    }

    @Test
    fun anImportAddsOnlyFilesThatAreNewAndWhoseVariantExists() {
        MediaBackup.open(example("stored.zip")).use { backup ->
            assertEquals(2, backup.filesToAdd(emptySet(), setOf(variantId)).size)
            assertEquals(
                listOf(videoId),
                backup.filesToAdd(setOf(photoId), setOf(variantId)).map { it.id },
            )
            assertTrue(backup.filesToAdd(emptySet(), emptySet()).isEmpty())
        }
    }

    @ParameterizedTest
    @CsvSource(
        "jpg, true",
        "mp4, true",
        "abcdefghij, true",
        "'', false",
        "abcdefghijk, false",
        "j.g, false",
        "a/b, false",
        "é, false",
    )
    fun aFileExtensionHasOneToTenLettersOrDigits(fileExtension: String, isValid: Boolean) {
        assertEquals(isValid, MediaBackupFile.of(photoId, variantId, fileExtension) != null)
    }

    @Test
    fun theIdOfAStoredFileIsItsNameWithoutTheExtension() {
        assertEquals(photoId, MediaBackupFile.idOfStoredFile("$photoId.jpg"))
        assertEquals(
            photoId,
            MediaBackupFile.idOfStoredFile("${photoId.toString().uppercase()}.jpg"),
        )
        assertNull(MediaBackupFile.idOfStoredFile("photo.jpg"))
        assertNull(MediaBackupFile.idOfStoredFile("1-1-1-1-1.jpg"))
    }

    @Test
    fun anArchiveIsToldApartFromAJsonBackupByItsFirstBytes() {
        assertTrue(MediaBackup.isArchive(example("stored.zip").readBytes()))
        assertFalse(MediaBackup.isArchive("{}".toByteArray()))
        assertFalse(MediaBackup.isArchive(ByteArray(0)))
    }

    @Test
    fun theVersionMatchesTheSchema() {
        val schema =
            Json.parseToJsonElement(RepoPaths.file("spec/media-backup.schema.json").readText())
                .jsonObject
        val version =
            schema
                .getValue("properties")
                .jsonObject
                .getValue("formatVersion")
                .jsonObject
                .getValue("const")

        assertEquals(version.jsonPrimitive.int, MediaBackup.CURRENT_VERSION)
    }
}
