package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import java.io.File
import java.util.UUID
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir

class PinnedVariantTests {
    @TempDir lateinit var folder: File
    private lateinit var store: GymStore
    private lateinit var ids: List<UUID>

    private fun openStore() = GymStore(GymLocalStorage(folder), LocalMediaStorage(folder))

    @BeforeEach
    fun pinThreeVariants() {
        store = openStore()
        val exercise = store.saveExercise(Exercise(name = "Bench Press"))
        ids =
            listOf("Barbell", "Machine", "Cable").map {
                store.saveVariant(Variant(exerciseId = exercise.id, equipment = it)).id
            }
        ids.forEach { store.setPinned(true, it) }
    }

    @Test
    fun pinsKeepTheirOrderCanBeRemovedAndSurviveARestart() {
        store.setPinned(false, ids[1])
        assertEquals(listOf(ids[0], ids[2]), store.state.value.pinnedVariantIds)
        assertEquals(listOf(ids[0], ids[2]), openStore().state.value.pinnedVariantIds)
    }

    @Test
    fun combinedVariantsStayPinnedOnceAsTheKeptOne() {
        assertTrue(store.mergeVariants(setOf(ids[0], ids[2]), ids[2], ""))
        assertEquals(listOf(ids[2], ids[1]), store.state.value.pinnedVariantIds)
    }

    @Test
    fun deletingAllDataRemovesThePins() {
        store.deleteAllData()
        assertEquals(emptyList<UUID>(), openStore().state.value.pinnedVariantIds)
    }
}
