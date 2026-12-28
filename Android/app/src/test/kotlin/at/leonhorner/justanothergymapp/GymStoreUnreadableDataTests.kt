package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.data.WorkoutColumn
import java.io.File
import java.time.Instant
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNotNull
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir
import org.junit.jupiter.params.ParameterizedTest
import org.junit.jupiter.params.provider.ValueSource

/**
 * Stored data that the app cannot read, for example after a damaged write or from a newer version.
 */
class GymStoreUnreadableDataTests {
    private val fixedNow = Instant.parse("2026-12-22T10:00:00Z")

    private fun makeStore(dir: File): GymStore =
        GymStore(
            storage = GymLocalStorage(dir),
            mediaStorage = LocalMediaStorage(dir),
            now = { fixedNow },
        )

    private fun dataFile(dir: File) = File(dir, "gym-data-v1.json")

    private fun storeWithUnreadableData(dir: File): GymStore {
        dataFile(dir).writeText(UNREADABLE)
        return makeStore(dir)
    }

    @ParameterizedTest
    @ValueSource(
        strings =
            [
                "{ not the data of the app",
                """{"formatVersion":99,"exportedAt":"2026-12-22T10:00:00Z","weightUnit":"kg"}""",
            ]
    )
    fun aChangeDoesNotReplaceStoredDataThatCannotBeRead(stored: String, @TempDir tempDir: File) {
        dataFile(tempDir).writeText(stored)
        val store = makeStore(tempDir)

        store.addGym("North")
        store.setWorkoutColumn(WorkoutColumn.Rir)

        assertEquals(stored, dataFile(tempDir).readText())
    }

    @Test
    fun unreadableDataIsReportedAndNoStandardExercisesAreAdded(@TempDir tempDir: File) {
        val store = storeWithUnreadableData(tempDir)

        assertNotNull(store.state.value.loadFailure)
        assertEquals(dataFile(tempDir), store.unreadableDataFile)
        assertEquals(0, store.addStandardExercises(useGerman = false))
    }

    @Test
    fun tryingAgainLoadsTheDataOnceItCanBeRead(@TempDir tempDir: File, @TempDir otherDir: File) {
        val readable = makeStore(otherDir).apply { addGym("North") }.exportBackupJson()
        val store = storeWithUnreadableData(tempDir)

        dataFile(tempDir).writeText(readable)
        store.reload()

        assertNull(store.state.value.loadFailure)
        assertNull(store.unreadableDataFile)
        assertEquals(listOf("North"), store.state.value.snapshot.gyms.map { it.name })
    }

    @Test
    fun startingEmptyMovesTheUnreadableFileAsideAndSavesAgain(@TempDir tempDir: File) {
        val store = storeWithUnreadableData(tempDir)

        store.startWithEmptyData()
        store.addGym("North")

        assertNull(store.state.value.loadFailure)
        assertEquals(
            UNREADABLE,
            File(tempDir, "gym-data-v1.unreadable-${fixedNow.epochSecond}.json").readText(),
        )
        assertEquals(listOf("North"), makeStore(tempDir).state.value.snapshot.gyms.map { it.name })
    }

    @Test
    fun startingEmptyKeepsSettingsAndOffersTheStandardExercisesAgain(@TempDir tempDir: File) {
        makeStore(tempDir).apply {
            addStandardExercises(useGerman = false)
            setWorkoutColumn(WorkoutColumn.Rir)
        }
        val store = storeWithUnreadableData(tempDir)

        store.startWithEmptyData()

        assertEquals(WorkoutColumn.Rir, store.state.value.workoutColumn)
        assertTrue(store.addStandardExercises(useGerman = false) > 0)
    }

    @Test
    fun startingEmptyChangesNothingWhileTheDataCanBeRead(@TempDir tempDir: File) {
        val store = makeStore(tempDir).apply { addGym("North") }

        store.startWithEmptyData()

        assertEquals(listOf("North"), store.state.value.snapshot.gyms.map { it.name })
    }

    private companion object {
        const val UNREADABLE = "{ not the data of the app"
    }
}
