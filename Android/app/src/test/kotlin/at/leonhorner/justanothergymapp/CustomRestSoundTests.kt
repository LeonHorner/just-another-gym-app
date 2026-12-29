package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.data.CustomRestSounds
import at.leonhorner.justanothergymapp.data.RestNotificationSettings
import at.leonhorner.justanothergymapp.data.RestNotificationSound
import java.io.File
import java.io.IOException
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir

class CustomRestSoundTests {
    @TempDir lateinit var directory: File

    private fun import(name: String, content: String) =
        CustomRestSounds(directory, isAudio = { it.readText() != "no audio" })
            .import(name, content.byteInputStream())

    @Test
    fun aNewFileReplacesTheEarlierOneUnderAnotherName() {
        val first = import("Air horn.mp3", "first")
        val second = import("Air horn.mp3", "second")

        assertEquals("Air horn", second.title)
        assertTrue(second.fileName.endsWith(".mp3"))
        assertFalse(first.fileName == second.fileName)
        assertEquals(listOf(second.fileName), directory.list()?.toList())
        assertEquals("second", File(directory, second.fileName).readText())
    }

    @Test
    fun aFileWithoutAudioIsRefusedAndTheEarlierOneStays() {
        val first = import("horn.mp3", "first")
        assertThrows(IOException::class.java) { import("text.mp3", "no audio") }
        assertEquals(listOf(first.fileName), directory.list()?.toList())
    }

    @Test
    fun theOwnSoundCanBeChosenOnceThereIsOne() {
        assertFalse(RestNotificationSound.CUSTOM in RestNotificationSettings().sounds)
        val sound = import("horn", "first")
        assertTrue(
            RestNotificationSound.CUSTOM in RestNotificationSettings(customSound = sound).sounds
        )
    }
}
