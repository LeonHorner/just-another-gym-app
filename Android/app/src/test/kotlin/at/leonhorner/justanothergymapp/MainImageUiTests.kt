package at.leonhorner.justanothergymapp

import android.app.Application
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ImageDecoder
import android.graphics.Paint
import androidx.activity.ComponentActivity
import androidx.compose.runtime.Composable
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performSemanticsAction
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.ImageCrop
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.data.AppPreferences
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.InMemoryPreferenceBackend
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.data.MainImage
import at.leonhorner.justanothergymapp.training.ActiveWorkoutDraftStore
import at.leonhorner.justanothergymapp.training.ActiveWorkoutSessionManager
import at.leonhorner.justanothergymapp.ui.AppShell
import at.leonhorner.justanothergymapp.ui.components.FullScreenHost
import at.leonhorner.justanothergymapp.ui.exercises.ExerciseDetailSheet
import at.leonhorner.justanothergymapp.ui.exercises.VariantEditorSheet
import at.leonhorner.justanothergymapp.ui.theme.JustAnotherGymAppTheme
import java.io.ByteArrayOutputStream
import java.io.File
import java.time.Instant
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], application = Application::class, qualifiers = "en-rUS-w393dp-h852dp-xhdpi")
class MainImageUiTests {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @get:Rule val folder = TemporaryFolder()

    private val now = Instant.ofEpochSecond(1_800_000_000)
    private val store by lazy {
        GymStore(GymLocalStorage(folder.root), LocalMediaStorage(folder.root), { now })
    }

    /** Robolectric crashes when the first picture is decoded on a background thread. */
    @Before
    fun decodeAPictureOnTheMainThread() {
        ImageDecoder.decodeBitmap(
            ImageDecoder.createSource(requireNotNull(store.mediaStorage.fileFor(aPhoto())))
        )
    }

    /** A wide drawing with a circle in the middle. */
    private fun aPhoto(color: Int = Color.rgb(200, 90, 40)): String {
        val bitmap = Bitmap.createBitmap(800, 600, Bitmap.Config.ARGB_8888)
        Canvas(bitmap).apply {
            drawColor(color)
            drawCircle(400f, 300f, 200f, Paint().apply { this.color = Color.WHITE })
        }
        val bytes = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.JPEG, 90, bytes)
        return store.mediaStorage.save(bytes.toByteArray().inputStream(), "jpg")
    }

    private fun variantOf(exercise: Exercise, equipment: String, mainImage: String?) =
        store.saveVariant(
            Variant(exerciseId = exercise.id, equipment = equipment),
            localMediaFilenames = listOfNotNull(mainImage),
            mainImage = mainImage?.let { MainImage(it) },
        )

    private fun show(content: @Composable () -> Unit) = compose.setContent {
        JustAnotherGymAppTheme { FullScreenHost { content() } }
    }

    private fun scrollToText(text: String, substring: Boolean = false) =
        compose
            .onNode(hasScrollToNodeAction())
            .performScrollToNode(hasText(text, substring = substring))

    @Test
    fun theStarChoosesOnePhotoAndASecondTapClearsIt() {
        val exercise = store.saveExercise(Exercise(name = "Own Press"))
        val files =
            listOf(aPhoto(), aPhoto(), store.mediaStorage.save("v".byteInputStream(), "mp4"))
        val variant =
            store.saveVariant(Variant(exerciseId = exercise.id, equipment = "Machine"), files)
        show { VariantEditorSheet(store, exercise.id, variant) {} }
        scrollToText("Tap the star on a photo", substring = true)
        val first = compose.onNodeWithContentDescription("Main image: Photo 1 of 3")
        val second = compose.onNodeWithContentDescription("Main image: Photo 2 of 3")
        compose.onNodeWithText("Adjust image section").assertDoesNotExist()
        compose.onNodeWithContentDescription("Main image: Video 3 of 3").assertDoesNotExist()

        first.performClick()
        second.performClick()

        first.assertIsOff()
        second.assertIsOn()
        compose.onNodeWithText("Adjust image section").assertExists()
        second.performClick()
        second.assertIsOff()
        first.performClick()
        compose.onNodeWithText("Save").performClick()
        assertEquals(MainImage(files[0]), store.state.value.mainImageByVariant[variant.id])
    }

    @Test
    fun theChosenSectionIsSavedWithTheVariant() {
        val exercise = store.saveExercise(Exercise(name = "Own Press"))
        val variant = variantOf(exercise, "Machine", aPhoto())
        show { VariantEditorSheet(store, exercise.id, variant) {} }
        scrollToText("Adjust image section")
        compose.onNode(hasScrollToNodeAction()).performScrollToNode(hasText("Adjust image section"))
        compose.onNodeWithText("Adjust image section").performClick()
        compose.waitUntil(5_000) {
            compose.onAllNodesWithText("Reset").fetchSemanticsNodes().isNotEmpty()
        }

        compose.onNodeWithContentDescription("Zoom").performSemanticsAction(
            SemanticsActions.SetProgress
        ) {
            it(2f)
        }
        // Showing more of the left moves the section to the edge of the photo.
        val moves =
            compose
                .onNodeWithContentDescription("Image section")
                .fetchSemanticsNode()
                .config[SemanticsActions.CustomActions]
        repeat(10) {
            compose.runOnIdle { moves.first { it.label == "Show more of the left" }.action() }
        }
        compose.onNodeWithText("Done").performClick()
        compose.onNodeWithText("Save").performClick()

        val saved = store.state.value.mainImageByVariant.getValue(variant.id)
        // The frame shows 600 / 800 / 2 of the width.
        assertEquals(ImageCrop(zoom = 2.0, centerX = 0.1875, centerY = 0.5), saved.crop)
    }

    @Test
    fun theDetailsShowTheImagesOfAllVariantsThatHaveOne() {
        val exercise = store.saveExercise(Exercise(name = "Own Press"))
        variantOf(exercise, "Machine", aPhoto())
        variantOf(exercise, "Barbell", null)
        show { ExerciseDetailSheet(store, exercise) {} }

        compose
            .onNode(hasContentDescription("Main image of Machine", substring = true))
            .assertExists()
        compose
            .onNode(hasContentDescription("Main image of Barbell", substring = true))
            .assertDoesNotExist()
    }

    @Test
    fun theStripNamesExerciseAndVariantOfAnImageAndShowsTheNameWithoutOne() {
        startWorkout()

        compose
            .onNodeWithContentDescription("1. Leg Press, Machine")
            .assertExists()
            .assertIsSelected()
        compose.onNodeWithContentDescription("2. Row, Cable").assertExists()
        compose.onNodeWithText("3. Curl").assertExists()
        compose.onNodeWithText("1. Leg Press").assertDoesNotExist()
    }

    private fun startWorkout() {
        val entries =
            listOf("Leg Press" to "Machine", "Row" to "Cable", "Curl" to "Dumbbell").map {
                (name, equipment) ->
                val exercise = store.saveExercise(Exercise(name = name))
                variantOf(exercise, equipment, if (name == "Curl") null else aPhoto())
                PlanExercise(exercise.id, sets = 2, repRange = RepRange(8, 12))
            }
        val day = TrainingDay(name = "Upper", exercises = entries)
        store.createPlan("Sample", PlanVersion(createdAt = now, days = listOf(day)))
        val manager =
            ActiveWorkoutSessionManager(
                compose.activity,
                store,
                ActiveWorkoutDraftStore(File(folder.root, "draft.json")),
            )
        compose.setContent {
            JustAnotherGymAppTheme {
                AppShell(store, AppPreferences(InMemoryPreferenceBackend()), manager)
            }
        }
        compose.onNodeWithText("Start Upper").performClick()
        compose.waitForIdle()
    }
}
