package at.leonhorner.justanothergymapp

import android.app.Application
import androidx.activity.ComponentActivity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performSemanticsAction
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
import org.junit.Assert.assertNull
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** The app is opened with stored data that it cannot read. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "en-rUS-w393dp-h852dp-xhdpi")
class DataRecoveryUiTests {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @get:Rule val folder = TemporaryFolder()

    private val unreadable = "{ not the data of the app"
    private val now = Instant.parse("2026-12-22T10:00:00Z")
    private lateinit var store: GymStore

    @Before
    fun openApp() {
        File(folder.root, "gym-data-v1.json").writeText(unreadable)
        store = GymStore(GymLocalStorage(folder.root), LocalMediaStorage(folder.root), { now })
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
    }

    /**
     * Touches do not reach the windows of dialogs in Robolectric, so buttons are triggered
     * directly.
     */
    private fun tap(text: String) {
        compose.onNodeWithText(text).performSemanticsAction(SemanticsActions.OnClick)
        compose.waitForIdle()
    }

    @Test
    fun unreadableDataIsExplainedInsteadOfShowingAnEmptyApp() {
        compose.onNodeWithText("Your data could not be read").assertIsDisplayed()
        compose.onNodeWithText("Plans").assertDoesNotExist()
    }

    @Test
    fun tryingAgainSaysThatTheDataStillCannotBeRead() {
        tap("Try again")

        compose.onNodeWithText("The data still cannot be read.").assertIsDisplayed()
        compose.onNodeWithText("Your data could not be read").assertIsDisplayed()
    }

    @Test
    fun startingEmptyOpensTheAppAndKeepsTheUnreadableFile() {
        tap("Start with empty data")
        tap("Start empty")

        compose.onNodeWithText("Your data could not be read").assertDoesNotExist()
        assertNull(store.state.value.loadFailure)
        assertEquals(
            unreadable,
            File(folder.root, "gym-data-v1.unreadable-${now.epochSecond}.json").readText(),
        )
    }
}
