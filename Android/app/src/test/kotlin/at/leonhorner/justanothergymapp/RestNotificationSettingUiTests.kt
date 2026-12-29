package at.leonhorner.justanothergymapp

import android.app.Application
import android.app.NotificationManager
import android.provider.Settings
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import at.leonhorner.justanothergymapp.data.RestNotificationSettings
import at.leonhorner.justanothergymapp.data.RestNotificationSound
import at.leonhorner.justanothergymapp.ui.settings.RestNotificationRows
import at.leonhorner.justanothergymapp.ui.theme.JustAnotherGymAppTheme
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "en-rUS-w393dp-h852dp-xhdpi")
class RestNotificationSettingUiTests {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private var settings by mutableStateOf(RestNotificationSettings())

    private fun show(isAllowed: Boolean, hasExplained: Boolean = true) {
        val manager = compose.activity.getSystemService(NotificationManager::class.java)
        shadowOf(manager).setNotificationsEnabled(isAllowed)
        compose.setContent {
            JustAnotherGymAppTheme {
                Column { RestNotificationRows(settings, hasExplained) { settings = it } }
            }
        }
    }

    @Test
    fun theSoundIsKeptWhileTheAlertIsOff() {
        show(isAllowed = true)
        compose.onNodeWithText(BLOCKED).assertDoesNotExist()

        compose.onNodeWithText("Sound").performClick()
        compose.onNodeWithText("Gong").performClick()
        assertEquals(RestNotificationSound.GONG, settings.sound)
        compose.onNodeWithText("Sound").performClick()
        compose.onNodeWithText("Silent").performClick()
        compose.onNodeWithText("Rest notification").performClick()
        compose.waitForIdle()

        val off = RestNotificationSettings(isOn = false, sound = RestNotificationSound.SILENT)
        assertEquals(off, settings)
        compose.onNodeWithText("Silent").assertDoesNotExist()
    }

    @Test
    fun aBlockedAlertLeadsToTheAndroidSettings() {
        show(isAllowed = false)
        compose.onNodeWithText(BLOCKED).assertExists()

        compose.onNodeWithText("Open Android settings").performClick()

        val intent = shadowOf(compose.activity).nextStartedActivity
        assertEquals(Settings.ACTION_APP_NOTIFICATION_SETTINGS, intent.action)
        assertEquals(
            compose.activity.packageName,
            intent.getStringExtra(Settings.EXTRA_APP_PACKAGE),
        )
    }

    @Test
    fun theHintDisappearsWithTheAlert() {
        show(isAllowed = false)
        compose.onNodeWithText("Rest notification").performClick()
        compose.onNodeWithText(BLOCKED).assertDoesNotExist()
    }

    @Test
    fun aPermissionThatWasNeverAskedForNeedsNoHint() {
        show(isAllowed = false, hasExplained = false)
        compose.onNodeWithText(BLOCKED).assertDoesNotExist()
    }

    private companion object {
        const val BLOCKED = "Notifications are not allowed for this app."
    }
}
