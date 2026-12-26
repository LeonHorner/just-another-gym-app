package at.leonhorner.justanothergymapp

import android.app.Application
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.data.AppPreferences
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.InMemoryPreferenceBackend
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.training.ActiveWorkoutDraftStore
import at.leonhorner.justanothergymapp.training.ActiveWorkoutSessionManager
import at.leonhorner.justanothergymapp.ui.AppShell
import at.leonhorner.justanothergymapp.ui.theme.JustAnotherGymAppTheme
import java.io.File
import java.time.Instant
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * Turns the suggestions off while a workout runs. The last session was 80 kg × 8 and 75 kg × 10.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], application = Application::class, qualifiers = "en-rUS-w393dp-h852dp-xhdpi")
class SuggestionSettingUiTests {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @get:Rule val folder = TemporaryFolder()

    private val now = Instant.ofEpochSecond(1_800_000_000)
    private lateinit var store: GymStore
    private lateinit var manager: ActiveWorkoutSessionManager

    @Before
    fun startWorkout() {
        store = GymStore(GymLocalStorage(folder.root), LocalMediaStorage(folder.root), { now })
        val exercise = store.saveExercise(Exercise(name = "Bench Press"))
        val variant =
            store.saveVariant(
                Variant(exerciseId = exercise.id, equipment = "Barbell", weightStep = 2.5)
            )
        val last =
            listOf(WorkoutSet(SetType.working, 80.0, 8), WorkoutSet(SetType.working, 75.0, 10))
        store.saveSession(
            WorkoutSession(
                startedAt = now.minusSeconds(86_400),
                exercises = listOf(SessionExercise(variantId = variant.id, sets = last)),
            )
        )
        val exercises = listOf(PlanExercise(exercise.id, sets = 2, repRange = RepRange(8, 12)))
        val day = TrainingDay(name = "Upper", exercises = exercises)
        store.createPlan("Sample", PlanVersion(createdAt = now, days = listOf(day)))
        manager =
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

    @Test
    fun theSwitchRemovesTheTextAndFillsInTheLastSession() {
        compose.onNodeWithText(REASON).assertExists()

        manager.minimizeWorkout()
        compose.onNodeWithText("More").performClick()
        compose.onNodeWithText("Suggest weight and reps").performClick()
        compose.waitForIdle()
        manager.openWorkoutScreen()
        compose.waitForIdle()

        assertFalse(store.state.value.suggestsWeights)
        compose.onNodeWithText(REASON).assertDoesNotExist()
        compose.onNode(hasText("80 kg × 8", substring = true)).assertExists()
        val sets = manager.activeController.value!!.state.value.exercises.single().sets
        assertEquals(listOf(80.0 to 8, 75.0 to 10), sets.map { it.weight to it.reps })
    }

    private companion object {
        const val REASON = "Hold weight and aim for +1 rep per set."
    }
}
