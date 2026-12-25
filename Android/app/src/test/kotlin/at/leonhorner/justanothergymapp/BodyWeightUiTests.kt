package at.leonhorner.justanothergymapp

import android.app.Application
import androidx.activity.ComponentActivity
import androidx.activity.ComponentDialog
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextReplacement
import at.leonhorner.justanothergymapp.core.model.BodyWeightEntry
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.ui.components.FullScreenHost
import at.leonhorner.justanothergymapp.ui.statistics.StatisticsScreen
import at.leonhorner.justanothergymapp.ui.theme.JustAnotherGymAppTheme
import java.time.Duration
import java.time.Instant
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowDialog

/** Logs, changes and deletes body weights from the statistics tab. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "en-rUS-w393dp-h852dp-xhdpi")
class BodyWeightUiTests {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @get:Rule val folder = TemporaryFolder()

    private val now = Instant.parse("2026-12-24T08:00:00Z")
    private lateinit var store: GymStore

    @Before
    fun openStatistics() {
        store = GymStore(GymLocalStorage(folder.root), LocalMediaStorage(folder.root), { now })
        compose.setContent {
            JustAnotherGymAppTheme { FullScreenHost { StatisticsScreen(store) } }
        }
    }

    /**
     * Touches do not reach the window of a bottom sheet in Robolectric, so its buttons are
     * triggered directly.
     */
    private fun SemanticsNodeInteraction.tap() {
        performSemanticsAction(SemanticsActions.OnClick)
        compose.waitForIdle()
    }

    private fun weights() = store.state.value.snapshot.bodyWeights.map { it.weight }

    @Test
    fun theFirstWeightCanBeLoggedWithoutAnyWorkout() {
        compose.onNodeWithText("Log weight").performClick()
        compose.onNodeWithText("Save").tap()
        compose.onNodeWithText("Enter a weight between 20 kg and 500 kg.").assertExists()

        compose.onNode(hasSetTextAction()).performTextReplacement("78.2")
        compose.onNodeWithText("Save").tap()

        assertEquals(listOf(78.2), weights())
        compose.onNodeWithText("78.2 kg").assertIsDisplayed()
    }

    @Test
    fun aLoggedWeightCanBeChangedAndDeletedInTheHistory() {
        store.saveBodyWeight(
            BodyWeightEntry(measuredAt = now.minus(Duration.ofDays(7)), weight = 79.6)
        )
        store.saveBodyWeight(BodyWeightEntry(measuredAt = now, weight = 78.2))
        compose.onNodeWithText("Today · −1.4 kg in 12 weeks").performClick()

        compose.onNodeWithText("79.6 kg").performClick()
        compose.onNodeWithContentDescription("Increase: Weight").tap()
        compose.onNodeWithText("Save").tap()
        assertEquals(listOf(79.7, 78.2), weights())

        compose.onNodeWithText("79.7 kg").performClick()
        compose.onNodeWithText("Delete entry").tap()
        compose.onNodeWithText("Delete").tap()
        assertEquals(listOf(78.2), weights())
        assertTrue(store.state.value.lastError == null)
    }

    @Test
    fun closingAChangedWeightAsksBeforeItIsLost() {
        store.saveBodyWeight(BodyWeightEntry(measuredAt = now, weight = 78.2))
        val close = SemanticsMatcher.keyIsDefined(SemanticsActions.Dismiss)
        compose.onNodeWithContentDescription("Log weight").performClick()
        compose.onNodeWithContentDescription("Increase: Weight").tap()

        compose.onAllNodes(close).onFirst().performSemanticsAction(SemanticsActions.Dismiss)
        compose.waitForIdle()
        compose.onNodeWithText("Discard changes?").assertExists()
        compose.onNodeWithText("Save").assertExists()

        compose.onNodeWithText("Discard").tap()
        compose.onNodeWithText("Save").assertDoesNotExist()
        assertEquals(listOf(78.2), weights())
    }

    @Test
    fun goingBackAlsoAsksBeforeAChangedWeightIsLost() {
        store.saveBodyWeight(BodyWeightEntry(measuredAt = now, weight = 78.2))
        compose.onNodeWithContentDescription("Log weight").performClick()
        compose.onNodeWithContentDescription("Increase: Weight").tap()

        goBack()
        compose.onNodeWithText("Discard changes?").assertExists()

        compose.onNodeWithText("Keep editing").tap()
        compose.onNodeWithText("Save").assertExists()
    }

    @Test
    fun goingBackClosesAnUnchangedWeightWithoutAsking() {
        store.saveBodyWeight(BodyWeightEntry(measuredAt = now, weight = 78.2))
        compose.onNodeWithContentDescription("Log weight").performClick()

        goBack()

        compose.onNodeWithText("Discard changes?").assertDoesNotExist()
        compose.onNodeWithText("Save").assertDoesNotExist()
    }

    /** The sheet has its own window, which receives the back button. */
    private fun goBack() {
        compose.waitForIdle()
        val sheet = ShadowDialog.getLatestDialog() as ComponentDialog
        compose.runOnUiThread { sheet.onBackPressedDispatcher.onBackPressed() }
        compose.waitForIdle()
    }
}
