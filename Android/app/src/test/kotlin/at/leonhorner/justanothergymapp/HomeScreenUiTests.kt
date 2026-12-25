package at.leonhorner.justanothergymapp

import android.app.Application
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.ui.theme.JustAnotherGymAppTheme
import at.leonhorner.justanothergymapp.ui.training.HomeScreen
import java.time.Instant
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * Starts days of a plan whose first day was trained and whose second day was skipped in cycle 1.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "en-rUS-w393dp-h852dp-xhdpi")
class HomeScreenUiTests {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @get:Rule val folder = TemporaryFolder()

    private val push = TrainingDay(name = "Push")
    private val legs = TrainingDay(name = "Legs")
    private val pull = TrainingDay(name = "Pull")
    private val arms = TrainingDay(name = "Arms")
    private val started = mutableListOf<TrainingDay>()

    @Before
    fun openHome() {
        var now = Instant.ofEpochSecond(1_800_000_000)
        val store = GymStore(GymLocalStorage(folder.root), LocalMediaStorage(folder.root), { now })
        val version = PlanVersion(createdAt = now, days = listOf(push, legs, pull, arms))
        val plan = store.createPlan("Sample", version)
        now = now.plusSeconds(86_400)
        store.saveSession(
            WorkoutSession(planVersionId = version.id, trainingDayId = push.id, startedAt = now)
        )
        now = now.plusSeconds(86_400)
        store.skipTrainingDay(legs.id, plan.id)
        compose.setContent {
            JustAnotherGymAppTheme {
                HomeScreen(
                    store = store,
                    activeWorkoutTitle = null,
                    onResumeWorkout = {},
                    onOpenCreatePlan = {},
                    onOpenBackupImport = {},
                    onStartPlanDay = { _, day, _ -> started += day },
                    onStartFreeWorkout = {},
                )
            }
        }
    }

    private fun tapDay(name: String, state: String? = null) {
        val row = if (state == null) hasText(name) else hasText(name) and hasText(state)
        compose.onNode(hasScrollToNodeAction()).performScrollToNode(row)
        compose.onNode(row).performClick()
        compose.waitForIdle()
    }

    @Test
    fun aTrainedDayIsMarkedAndStartsAfterTheNotice() {
        tapDay("Push", state = "Done")

        compose.onNodeWithText("Already done in cycle 1.", substring = true).assertExists()
        assertEquals(emptyList<TrainingDay>(), started)

        compose.onNodeWithText("Start Push").performClick()
        assertEquals(listOf(push), started)
    }

    @Test
    fun aSkippedDayIsMarkedAndTheNoticeCanBeCanceled() {
        tapDay("Legs", state = "Skipped")

        compose.onNodeWithText("Training it now makes it up.", substring = true).assertExists()
        compose.onNodeWithText("Cancel").performClick()
        compose.waitForIdle()

        compose
            .onNodeWithText("Training it now makes it up.", substring = true)
            .assertDoesNotExist()
        assertEquals(emptyList<TrainingDay>(), started)
    }

    @Test
    fun anOpenDayStartsRightAway() {
        tapDay("Arms")

        assertEquals(listOf(arms), started)
    }
}
