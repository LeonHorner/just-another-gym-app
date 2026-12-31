package at.leonhorner.justanothergymapp

import android.app.Application
import androidx.activity.ComponentActivity
import androidx.compose.runtime.Composable
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.hasScrollAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToNode
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.ui.components.FullScreenHost
import at.leonhorner.justanothergymapp.ui.exercises.ExerciseDetailSheet
import at.leonhorner.justanothergymapp.ui.theme.JustAnotherGymAppTheme
import at.leonhorner.justanothergymapp.ui.training.ExerciseRestDialog
import java.time.Instant
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "en-rUS-w393dp-h852dp-xhdpi")
class ExerciseRestUiTests {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @get:Rule val folder = TemporaryFolder()

    private val store by lazy {
        GymStore(
            GymLocalStorage(folder.root),
            LocalMediaStorage(folder.root),
            { Instant.parse("2026-12-22T12:00:00Z") },
        )
    }

    private fun show(content: @Composable () -> Unit) = compose.setContent {
        JustAnotherGymAppTheme { FullScreenHost { content() } }
    }

    @Test
    fun anOwnDefaultRestStartsAtTheAppDefaultAndIsSavedWithTheExercise() {
        val exercise = store.saveExercise(Exercise(name = "Press"))
        show { ExerciseDetailSheet(store, exercise) {} }
        compose.onNode(hasScrollAction()).performScrollToNode(hasText("App (90 s)"))
        compose.onNodeWithText("App (90 s)").assertIsSelected()

        compose.onNodeWithText("Custom").performScrollTo().performClick()
        compose
            .onNodeWithContentDescription("Increase: Rest: 90 s")
            .performScrollTo()
            .performClick()
        compose.onNodeWithText("Rest: 105 s").assertExists()
        compose.onNodeWithText("Save").performClick()

        val saved = store.state.value.snapshot.exercises.map { it.defaultRestSeconds }
        assertEquals(listOf(105), saved)
    }

    @Test
    fun theRestOfTheWorkoutIsChosenFromPresetsAndOnlyAppliedWhenSaved() {
        val saved = mutableListOf<Int>()
        show { ExerciseRestDialog("Press", 90, onSave = { saved += it }, onDismiss = {}) }
        compose.onNodeWithText("1:30").assertIsSelected()

        compose.onNodeWithText("2:30").performClick()
        assertEquals(emptyList<Int>(), saved)
        compose.onNodeWithText("Save").performClick()

        assertEquals(listOf(150), saved)
    }
}
