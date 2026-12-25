package at.leonhorner.justanothergymapp

import android.app.Application
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material3.OutlinedTextField
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeUp
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.ui.components.dismissesKeyboard
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** When a form keeps and closes the keyboard, which follows the focus of its text field. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "en-rUS-w393dp-h852dp-xhdpi")
class KeyboardUiTests {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    /**
     * The test window gives a cleared focus back to the field at once, so the changes are recorded.
     */
    private val focusChanges = mutableListOf<Boolean>()
    private var formHeight by mutableStateOf(700.dp)

    @Before
    fun openFormWithFieldAtTheEnd() {
        compose.setContent {
            Box(Modifier.height(formHeight).dismissesKeyboard()) {
                LazyColumn(Modifier.testTag("form")) {
                    item { Spacer(Modifier.fillMaxWidth().height(620.dp)) }
                    item {
                        OutlinedTextField(
                            value = "",
                            onValueChange = {},
                            modifier =
                                Modifier.testTag("field").onFocusChanged {
                                    focusChanges += it.isFocused
                                },
                        )
                    }
                }
            }
        }
        compose.onNodeWithTag("field").performClick()
        compose.onNodeWithTag("field").assertIsFocused()
        focusChanges.clear()
    }

    @Test
    fun `keeps the field focused when the form scrolls to it above the opening keyboard`() {
        formHeight = 350.dp

        compose.onNodeWithTag("field").assertIsDisplayed()
        assertEquals(emptyList<Boolean>(), focusChanges)
    }

    @Test
    fun `closes the keyboard when the user scrolls`() {
        compose.onNodeWithTag("form").performTouchInput { swipeUp() }

        compose.waitForIdle()
        assertEquals(false, focusChanges.firstOrNull())
    }

    @Test
    fun `closes the keyboard on a tap on an empty area`() {
        compose.onNodeWithTag("form").performTouchInput {
            down(topCenter)
            up()
        }

        compose.waitForIdle()
        assertEquals(false, focusChanges.firstOrNull())
    }
}
