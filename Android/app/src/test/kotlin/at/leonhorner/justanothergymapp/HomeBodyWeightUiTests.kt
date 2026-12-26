package at.leonhorner.justanothergymapp

import android.app.Application
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextReplacement
import at.leonhorner.justanothergymapp.core.model.BodyWeightEntry
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.ui.bodyweight.LocalTracksBodyWeight
import at.leonhorner.justanothergymapp.ui.theme.JustAnotherGymAppTheme
import at.leonhorner.justanothergymapp.ui.training.HomeScreen
import java.time.Duration
import java.time.Instant
import java.time.ZoneId
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Logs a body weight from the week card of the start screen. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "en-rUS-w393dp-h852dp-xhdpi")
class HomeBodyWeightUiTests {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @get:Rule val folder = TemporaryFolder()

    private val now =
        Instant.parse("2026-12-24T00:00:00Z")
            .atZone(ZoneId.systemDefault())
            .toLocalDate()
            .atTime(12, 0)
            .atZone(ZoneId.systemDefault())
            .toInstant()
    private lateinit var store: GymStore

    @Before
    fun createStore() {
        store = GymStore(GymLocalStorage(folder.root), LocalMediaStorage(folder.root), { now })
        // Without a plan or workout the start screen shows the welcome choices instead of the week.
        store.createPlan(
            "Sample",
            PlanVersion(createdAt = now, days = listOf(TrainingDay(name = "Push"))),
        )
    }

    private fun openHome(tracksBodyWeight: Boolean = true) {
        compose.setContent {
            CompositionLocalProvider(LocalTracksBodyWeight provides tracksBodyWeight) {
                JustAnotherGymAppTheme {
                    HomeScreen(
                        store = store,
                        activeWorkoutTitle = null,
                        onResumeWorkout = {},
                        onOpenCreatePlan = {},
                        onOpenBackupImport = {},
                        onStartPlanDay = { _, _, _ -> },
                        onStartFreeWorkout = {},
                    )
                }
            }
        }
    }

    private fun logWeight(age: Duration) {
        store.saveBodyWeight(BodyWeightEntry(measuredAt = now.minus(age), weight = 78.2))
    }

    @Test
    fun theFirstWeightIsLoggedFromTheRow() {
        openHome()
        compose.onNodeWithText("Body weight").performClick()
        compose.onNode(hasSetTextAction()).performTextReplacement("78.2")
        // Touches do not reach the window of a bottom sheet in Robolectric.
        compose.onNodeWithText("Save").performSemanticsAction(SemanticsActions.OnClick)
        compose.waitForIdle()

        assertEquals(listOf(78.2), store.state.value.snapshot.bodyWeights.map { it.weight })
        compose.onNodeWithText("78.2 kg").assertIsDisplayed()
        compose.onNodeWithText("Today").assertIsDisplayed()
    }

    @Test
    fun aWeightOfThePreviousCalendarDayIsFromYesterday() {
        logWeight(Duration.ofHours(13))
        openHome()

        compose.onNodeWithText("Yesterday").assertIsDisplayed()
    }

    @Test
    fun anOlderWeightShowsItsAgeInDays() {
        logWeight(Duration.ofDays(2))
        openHome()

        compose.onNodeWithText("2 days ago").assertIsDisplayed()
    }

    @Test
    fun theRowIsHiddenWhenBodyWeightIsTurnedOff() {
        logWeight(Duration.ZERO)
        openHome(tracksBodyWeight = false)

        compose.onNodeWithText("This week").assertExists()
        compose.onNodeWithText("78.2 kg").assertDoesNotExist()
        compose.onNodeWithText("Log").assertDoesNotExist()
    }
}
