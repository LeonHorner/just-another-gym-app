package at.leonhorner.justanothergymapp

import android.app.Application
import androidx.activity.ComponentActivity
import androidx.compose.runtime.Composable
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isToggleable
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.ui.components.FullScreenHost
import at.leonhorner.justanothergymapp.ui.settings.GymsManagementSheet
import at.leonhorner.justanothergymapp.ui.theme.JustAnotherGymAppTheme
import at.leonhorner.justanothergymapp.ui.training.HomeScreen
import java.time.Instant
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** A gym the user no longer trains at is kept, but not offered before a workout. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "en-rUS-w393dp-h852dp-xhdpi")
class InactiveGymUiTests {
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
    fun aGymIsMarkedAsInactiveInItsSettingsAndNoLongerSelected() {
        val north = store.addGym("North")!!
        show { GymsManagementSheet(store) {} }
        compose.onNodeWithText("North").performClick()

        compose.onNode(isToggleable() and hasText("Inactive")).performClick()

        val state = store.state.value
        assertEquals(listOf(north.copy(isInactive = true)), state.snapshot.gyms)
        assertNull(state.lastSelectedGymId)
    }

    @Test
    fun aWorkoutIsOnlyOfferedAtActiveGyms() {
        val north = store.addGym("North")!!
        store.addGym("South")
        store.saveSession(WorkoutSession(gymId = north.id, startedAt = store.now()))
        store.setGymInactive(north.id, true)
        show {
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

        compose.onNodeWithText("South").performClick()

        compose.onNodeWithText("No gym selected").assertExists()
        compose.onNodeWithText("North").assertDoesNotExist()
    }
}
