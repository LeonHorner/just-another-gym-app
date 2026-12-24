package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.io.TempDir
import org.junit.jupiter.params.ParameterizedTest
import org.junit.jupiter.params.provider.ValueSource
import java.io.File
import java.time.Instant

/** Stored data that the app cannot read, for example after a damaged write or from a newer version. */
class GymStoreUnreadableDataTests {
    private val fixedNow = Instant.parse("2026-12-22T10:00:00Z")

    private fun makeStore(dir: File): GymStore = GymStore(
        storage = GymLocalStorage(dir),
        mediaStorage = LocalMediaStorage(dir),
        now = { fixedNow },
    )

    private fun dataFile(dir: File) = File(dir, "gym-data-v1.json")

    @ParameterizedTest
    @ValueSource(
        strings = [
            "{ not the data of the app",
            """{"formatVersion":99,"exportedAt":"2026-12-22T10:00:00Z","weightUnit":"kg"}""",
        ],
    )
    fun aChangeDoesNotReplaceStoredDataThatCannotBeRead(stored: String, @TempDir tempDir: File) {
        dataFile(tempDir).writeText(stored)
        val store = makeStore(tempDir)

        store.addGym("North")
        store.setShowRIRColumn(true)

        assertEquals(stored, dataFile(tempDir).readText())
    }
}
