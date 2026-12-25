package at.leonhorner.justanothergymapp

import android.app.Application
import androidx.activity.ComponentActivity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performSemanticsAction
import at.leonhorner.justanothergymapp.data.AppPreferences
import at.leonhorner.justanothergymapp.data.BackupSharing
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.InMemoryPreferenceBackend
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.ui.components.FullScreenHost
import at.leonhorner.justanothergymapp.ui.settings.BackupSheet
import at.leonhorner.justanothergymapp.ui.theme.JustAnotherGymAppTheme
import java.time.Instant
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Creates backups with and without photos and videos on one screen. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "en-rUS-w393dp-h852dp-xhdpi")
class BackupSheetUiTests {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @get:Rule val folder = TemporaryFolder()

    @Before
    fun openSheet() {
        val now = Instant.parse("2026-12-24T12:00:00Z")
        val store = GymStore(GymLocalStorage(folder.root), LocalMediaStorage(folder.root), { now })
        val preferences = AppPreferences(InMemoryPreferenceBackend())
        compose.setContent {
            JustAnotherGymAppTheme {
                FullScreenHost { BackupSheet(store, preferences, onDismiss = {}) }
            }
        }
    }

    private fun tap(text: String) {
        compose
            .onNode(hasText(text) and hasClickAction())
            .performSemanticsAction(SemanticsActions.OnClick)
        compose.waitForIdle()
    }

    private fun createBackup() {
        tap("Create backup")
        compose.waitUntil(10_000) {
            compose.onAllNodesWithText("Save to a file").fetchSemanticsNodes().isNotEmpty()
        }
        compose.onNodeWithText("Share").assertExists()
    }

    private fun createdFiles() =
        BackupSharing.createdDirectory(compose.activity).list().orEmpty().map {
            it.substringAfterLast('.')
        }

    @Test
    fun theOptionsForPhotosAndVideosOnlyShowWithThem() {
        compose.onNodeWithText("Reduce videos").assertDoesNotExist()

        tap("With photos and videos")

        compose.onNodeWithText("Reduce videos").assertExists()
        compose.onNodeWithText("Convert for other devices").assertExists()
    }

    @Test
    fun aBackupOfTheDataCanBeSavedOrShared() {
        createBackup()

        assertEquals(listOf("json"), createdFiles())
    }

    @Test
    fun changingTheContentNeedsANewBackup() {
        createBackup()

        tap("With photos and videos")
        compose.onNodeWithText("Save to a file").assertDoesNotExist()

        createBackup()
        assertEquals(listOf("zip"), createdFiles())
    }
}
