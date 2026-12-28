package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.ui.exercises.formatVideoTime
import java.io.File
import java.io.IOException
import java.time.Duration
import org.junit.jupiter.api.Assertions.assertArrayEquals
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir
import org.junit.jupiter.params.ParameterizedTest
import org.junit.jupiter.params.provider.CsvSource

class LocalMediaStorageTests {
    @ParameterizedTest
    @CsvSource(
        "a.jpg, false",
        "a.heic, false",
        "a.mp4, true",
        "a.MOV, true",
        "a.3gp, true",
        "mov, false",
    )
    fun aVideoIsRecognizedByItsExtension(filename: String, isVideo: Boolean) {
        assertEquals(isVideo, LocalMediaStorage.isVideo(filename))
    }

    @ParameterizedTest
    @CsvSource(
        nullValues = ["null"],
        value =
            [
                "image/jpeg, jpg",
                "image/heic, heic",
                "video/mp4, mp4",
                "video/quicktime, mov",
                "video/unknown, mp4",
                "null, jpg",
            ],
    )
    fun aPickedFileKeepsItsFormat(mimeType: String?, extension: String) {
        assertEquals(extension, LocalMediaStorage.fileExtension(mimeType))
    }

    @Test
    fun aStoredFileHasTheContentOfTheOriginal(@TempDir folder: File) {
        val storage = LocalMediaStorage(folder)

        val filename = storage.save(byteArrayOf(1, 2, 3).inputStream(), "mp4")

        assertArrayEquals(byteArrayOf(1, 2, 3), storage.fileFor(filename)?.readBytes())
    }

    @Test
    fun anEmptyFileIsRejectedAndLeavesNothingBehind(@TempDir folder: File) {
        val storage = LocalMediaStorage(folder)

        assertThrows(IOException::class.java) { storage.save(byteArrayOf().inputStream(), "jpg") }

        assertEquals(emptyList<File>(), folder.walk().filter { it.isFile }.toList())
    }

    @ParameterizedTest
    @CsvSource("0, 0:00", "12999, 0:12", "59999, 0:59", "60000, 1:00", "3600000, 60:00")
    fun theLengthOfAVideoIsShownInMinutesAndSeconds(milliseconds: Long, shown: String) {
        assertEquals(shown, formatVideoTime(Duration.ofMillis(milliseconds)))
    }
}
