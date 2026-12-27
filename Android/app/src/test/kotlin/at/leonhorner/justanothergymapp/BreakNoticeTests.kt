package at.leonhorner.justanothergymapp

import android.app.Application
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.hasContentDescription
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
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Starts a day with Bench and Squat, last done with 100 kg × 10 and 9 a number of days ago. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "en-rUS-w393dp-h852dp-xhdpi")
class BreakNoticeTests {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @get:Rule val folder = TemporaryFolder()

    private val now = Instant.ofEpochSecond(1_800_000_000)
    private lateinit var manager: ActiveWorkoutSessionManager

    private val workout
        get() = manager.activeController.value!!.state.value

    private val weights
        get() = workout.exercises.map { item -> item.sets.map { it.weight }.distinct().single() }

    private fun startWorkout(benchDaysAgo: Long, squatDaysAgo: Long, suggests: Boolean = true) {
        val store = GymStore(GymLocalStorage(folder.root), LocalMediaStorage(folder.root), { now })
        store.setSuggestsWeights(suggests)
        val exercises =
            listOf("Bench" to benchDaysAgo, "Squat" to squatDaysAgo).map { (name, days) ->
                val exercise = store.saveExercise(Exercise(name = name))
                val variant =
                    store.saveVariant(
                        Variant(exerciseId = exercise.id, equipment = "Barbell", weightStep = 2.5)
                    )
                val sets = listOf(10, 9).map { WorkoutSet(SetType.working, 100.0, it) }
                store.saveSession(
                    WorkoutSession(
                        startedAt = now.minusSeconds(days * 86_400),
                        exercises = listOf(SessionExercise(variantId = variant.id, sets = sets)),
                    )
                )
                PlanExercise(exercise.id, sets = 2, repRange = RepRange(8, 12))
            }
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

    private fun answer(text: String) {
        compose.onNodeWithText(text).performClick()
        compose.waitForIdle()
    }

    @Test
    fun applyingToAllLowersOnlyExercisesAfterALongBreak() {
        startWorkout(benchDaysAgo = 50, squatDaysAgo = 16)
        assertEquals(listOf(100.0, 100.0), weights)

        answer("Apply to all")

        assertEquals(listOf(80.0, 100.0), weights)
        assertEquals(listOf(10, 9), workout.exercises[0].sets.map { it.reps })
        assertEquals(listOf(10, 9), workout.exercises[1].sets.map { it.reps })
        assertFalse(workout.showsBreakNotice)
    }

    @Test
    fun decidingForEachExerciseLeavesTheSuggestions() {
        startWorkout(benchDaysAgo = 30, squatDaysAgo = 30)

        answer("Decide for each exercise")
        assertEquals(listOf(100.0, 100.0), weights)
        assertTrue(workout.exercises.all { it.hasOpenBreakWeight })
        compose.onNodeWithText("4 weeks off. Start lighter today?").assertExists()
        answer("Use 90 kg")

        assertEquals(listOf(90.0, 100.0), weights)
        assertEquals(listOf(false, true), workout.exercises.map { it.hasOpenBreakWeight })
    }

    @Test
    fun theWeightOfOneExerciseCanBeKept() {
        startWorkout(benchDaysAgo = 30, squatDaysAgo = 30)

        answer("Decide for each exercise")
        answer("Keep 100 kg")

        assertEquals(listOf(100.0, 100.0), weights)
        assertEquals(listOf(false, true), workout.exercises.map { it.hasOpenBreakWeight })
    }

    @Test
    fun aScreenReaderHearsTheWeightChangeInWords() {
        startWorkout(benchDaysAgo = 30, squatDaysAgo = 16)

        compose.onNode(hasContentDescription("90 kg instead of 100 kg")).assertExists()
    }

    @Test
    fun keepingAllWeightsAnswersEverySuggestion() {
        startWorkout(benchDaysAgo = 30, squatDaysAgo = 30)

        answer("Keep all weights")

        assertEquals(listOf(100.0, 100.0), weights)
        assertFalse(workout.exercises.any { it.hasOpenBreakWeight })
        assertFalse(workout.showsBreakNotice)
    }

    @Test
    fun aShortBreakIsNotAskedAbout() {
        startWorkout(benchDaysAgo = 16, squatDaysAgo = 7)

        assertFalse(workout.showsBreakNotice)
        assertEquals(listOf(10, 9), workout.exercises[0].sets.map { it.reps })
        assertEquals(listOf(11, 10), workout.exercises[1].sets.map { it.reps })
    }

    @Test
    fun nothingIsAskedWithoutSuggestions() {
        startWorkout(benchDaysAgo = 50, squatDaysAgo = 50, suggests = false)

        assertFalse(workout.showsBreakNotice)
        assertEquals(listOf(100.0, 100.0), weights)
    }
}
