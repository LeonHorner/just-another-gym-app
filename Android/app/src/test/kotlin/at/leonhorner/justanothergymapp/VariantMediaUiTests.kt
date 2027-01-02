package at.leonhorner.justanothergymapp

import android.app.Application
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.training.ActiveExerciseItem
import at.leonhorner.justanothergymapp.ui.components.FullScreenHost
import at.leonhorner.justanothergymapp.ui.exercises.ExerciseDetailSheet
import at.leonhorner.justanothergymapp.ui.exercises.VariantEditorSheet
import at.leonhorner.justanothergymapp.ui.theme.JustAnotherGymAppTheme
import at.leonhorner.justanothergymapp.ui.training.ActiveExerciseDetailSheet
import java.io.File
import java.time.Instant
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** The files are no real pictures, so the previews only show that they cannot be read. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "en-rUS-w393dp-h852dp-xhdpi")
class VariantMediaUiTests {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @get:Rule val folder = TemporaryFolder()

    private val store by lazy {
        GymStore(
            GymLocalStorage(folder.root),
            LocalMediaStorage(folder.root),
            { Instant.parse("2026-12-22T12:00:00Z") },
        )
    }
    private val exercise by lazy { store.saveExercise(Exercise(name = "Own Press")) }

    private fun aFile(extension: String) =
        store.mediaStorage.save(byteArrayOf(1).inputStream(), extension)

    private fun variant(settings: String, vararg files: String) =
        store.saveVariant(
            Variant(exerciseId = exercise.id, equipment = "Machine", settings = settings),
            localMediaFilenames = files.toList(),
        )

    private fun show(content: @androidx.compose.runtime.Composable () -> Unit) =
        compose.setContent {
            JustAnotherGymAppTheme { FullScreenHost { content() } }
        }

    private fun showInWorkout(variant: Variant) {
        val item =
            ActiveExerciseItem(
                exerciseId = exercise.id,
                variantId = variant.id,
                repRange = RepRange(8, 12),
                plannedSets = 1,
                restSeconds = 90,
                sets = emptyList(),
            )
        show { ActiveExerciseDetailSheet(exercise, variant, item, WeightUnit.kg, store) {} }
    }

    @Test
    fun theWorkoutShowsPhotosAndVideosBelowTheMachineSettings() {
        showInWorkout(variant("Seat 4", aFile("jpg"), aFile("mp4")))

        val settings = compose.onNodeWithText("Seat 4").getBoundsInRoot()
        val photo = compose.onNodeWithContentDescription("Photo 1 of 2").getBoundsInRoot()
        assertTrue(photo.top >= settings.bottom)
        compose.onNodeWithContentDescription("Video 2 of 2").assertExists()
    }

    @Test
    fun theWorkoutShowsPhotosOfAMachineWithoutOtherDetails() {
        showInWorkout(variant("", aFile("jpg")))

        compose.onNodeWithText("Photos and videos").assertExists()
        compose.onNodeWithContentDescription("Photo 1 of 1").assertExists()
    }

    @Test
    fun aMissingFileIsNotOfferedInTheWorkout() {
        showInWorkout(variant("Seat 4", "missing.jpg"))

        compose.onNodeWithContentDescription("Photo 1 of 1").assertDoesNotExist()
    }

    @Test
    fun aTapOpensTheFileInFullSizeAndCloseLeadsBack() {
        showInWorkout(variant("Seat 4", aFile("jpg"), aFile("jpg")))

        compose.onNodeWithContentDescription("Photo 2 of 2").performClick()

        compose.onNodeWithText("2 of 2").assertExists()
        // Every sheet below the open file is hidden from the screen reader and so from this test.
        compose.onNodeWithContentDescription("Close").performClick()
        compose.onNodeWithText("2 of 2").assertDoesNotExist()
        compose.onNodeWithText("Seat 4").assertExists()
    }

    @Test
    fun theLibraryShowsThePreviewsOfAVariant() {
        variant("", aFile("jpg"))
        show { ExerciseDetailSheet(store, exercise) {} }

        compose
            .onNode(hasScrollToNodeAction())
            .performScrollToNode(hasContentDescription("Photo 1 of 1"))

        compose.onNodeWithContentDescription("Photo 1 of 1").assertExists()
    }

    @Test
    fun aFileIsDeletedOnlyWhenTheVariantIsSaved() {
        val kept = aFile("jpg")
        val removed = aFile("mp4")
        val variant = variant("", kept, removed)
        show { VariantEditorSheet(store, exercise.id, variant) {} }
        compose
            .onNode(hasScrollToNodeAction())
            .performScrollToNode(hasContentDescription("Delete: Video 2 of 2"))

        compose.onNodeWithContentDescription("Delete: Video 2 of 2").performClick()

        compose.onNodeWithContentDescription("Photo 1 of 1").assertExists()
        assertEquals(listOf(kept, removed), store.mediaFilesOf(variant.id))
        compose.onNodeWithText("Save").performClick()
        assertEquals(listOf(kept), store.mediaFilesOf(variant.id))
        assertEquals(null, store.mediaStorage.fileFor(removed))
    }

    @Test
    fun anEditThatCannotBeStoredKeepsTheRemovedFileAndIsNotHandedOn() {
        val removed = aFile("mp4")
        val variant = variant("", removed)
        var saved: Variant? = null
        show { VariantEditorSheet(store, exercise.id, variant, onSaved = { saved = it }) {} }
        compose
            .onNode(hasScrollToNodeAction())
            .performScrollToNode(hasContentDescription("Delete: Video 1 of 1"))
        compose.onNodeWithContentDescription("Delete: Video 1 of 1").performClick()
        // Storing fails while a directory is in the way.
        File(folder.root, "gym-data-v1.json.tmp/blocker").mkdirs()

        compose.onNodeWithText("Save").performClick()

        assertEquals(listOf(removed), store.mediaFilesOf(variant.id))
        assertEquals(null, saved)
    }
}
