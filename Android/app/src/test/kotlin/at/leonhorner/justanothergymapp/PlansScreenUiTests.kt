package at.leonhorner.justanothergymapp

import android.app.Application
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextReplacement
import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.TrainingDay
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
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Opens the plan "Winter" from the list of all plans while "Summer" is active. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "en-rUS-w393dp-h852dp-xhdpi")
class PlansScreenUiTests {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @get:Rule val folder = TemporaryFolder()

    private lateinit var store: GymStore
    private lateinit var summer: Plan
    private lateinit var winter: Plan

    private val state
        get() = store.state.value

    @Before
    fun showInactivePlan() {
        store =
            GymStore(
                GymLocalStorage(folder.root),
                LocalMediaStorage(folder.root),
                { Instant.ofEpochSecond(1_800_000_000) },
            )
        summer = store.createPlan("Summer", version("Beach day"))
        winter = store.createPlan("Winter", version("Snow day"))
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
        compose.onNodeWithText("Plans").performClick()
        compose.onNodeWithText("All plans").performClick()
        compose.onNode(hasText("Winter") and hasClickAction()).performClick()
        compose.waitForIdle()
    }

    private fun version(day: String) =
        PlanVersion(createdAt = store.now(), days = listOf(TrainingDay(name = day)))

    @Test
    fun showingAPlanDoesNotActivateIt() {
        compose.onNodeWithText("Snow day").assertExists()

        assertEquals(summer.id, state.activePlanId)
    }

    @Test
    fun theButtonActivatesTheShownPlan() {
        compose.onNodeWithText("Use as active plan").performClick()

        assertEquals(winter.id, state.activePlanId)
        compose.onNodeWithText("Snow day").assertExists()
        compose.onAllNodesWithText("Use as active plan").assertCountEquals(0)
    }

    @Test
    fun savingTheShownPlanLeavesTheOtherOneActive() {
        compose.onNodeWithContentDescription("More plan actions").performClick()
        compose.onNodeWithText("Edit plan").performClick()
        compose.onNode(hasSetTextAction() and hasText("Winter")).performTextReplacement("Cold")
        compose.onNodeWithText("Save").performClick()

        assertEquals(listOf("Summer", "Cold"), state.snapshot.plans.map { it.name })
        assertEquals(summer.id, state.activePlanId)
    }

    @Test
    fun onlyTheCardInThePlansTabHasAPencil() {
        compose.onAllNodesWithContentDescription("Edit plan").assertCountEquals(0)

        closeAllPlans()

        compose.onNodeWithContentDescription("Edit plan").assertExists()
    }

    @Test
    fun deletingTheShownPlanGoesBackToTheActiveOne() {
        compose.onNodeWithContentDescription("More plan actions").performClick()
        compose.onNodeWithText("Delete plan").performClick()
        compose.onNodeWithText("Delete").performClick()

        assertEquals(listOf(summer.id), state.snapshot.plans.map { it.id })
        assertEquals(summer.id, state.activePlanId)
        compose.onAllNodesWithText("Snow day").assertCountEquals(0)
    }

    @Test
    fun theArrowsInTheCardSwitchTheActivePlan() {
        closeAllPlans()

        compose.onNodeWithContentDescription("Switch active plan").performClick()
        compose.onNodeWithText("Winter").performClick()

        assertEquals(winter.id, state.activePlanId)
        compose.onNodeWithText("Snow day").assertExists()
        compose.onAllNodesWithText("Beach day").assertCountEquals(0)
    }

    @Test
    fun aSinglePlanHasNothingToSwitchTo() {
        store.deletePlan(winter.id)
        closeAllPlans()

        compose.onNodeWithText("Beach day").assertExists()
        compose.onAllNodesWithContentDescription("Switch active plan").assertCountEquals(0)
    }

    /** Back to the plans tab, where the card of the active plan is. */
    private fun closeAllPlans() {
        while (
            compose.onAllNodesWithContentDescription("Close").fetchSemanticsNodes().isNotEmpty()
        ) {
            compose.onAllNodesWithContentDescription("Close").onLast().performClick()
            compose.waitForIdle()
        }
    }
}
