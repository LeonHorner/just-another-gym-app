package at.leonhorner.justanothergymapp

import android.app.Application
import androidx.activity.ComponentActivity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.training.ActiveSetRow
import at.leonhorner.justanothergymapp.ui.theme.JustAnotherGymAppTheme
import at.leonhorner.justanothergymapp.ui.training.SetInputBottomSheet
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Rule
import org.junit.Test
import org.junit.rules.ExternalResource
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * Entering a set with the font at double size. The screen is as low as the part of a phone that the
 * open keyboard leaves free.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], application = Application::class, qualifiers = "de-rDE-w360dp-h480dp-xhdpi")
class SetInputSheetUiTests {
    /** The sheet is a window of its own and takes the font size from the device. */
    @get:Rule(order = 0)
    val largeFont =
        object : ExternalResource() {
            override fun before() = RuntimeEnvironment.setFontScale(2f)
        }

    @get:Rule(order = 1) val compose = createAndroidComposeRule<ComponentActivity>()

    private var savedReps: Int? = null
    private var savedRir: Int? = null

    private fun openSheet(weight: Double?) {
        compose.setContent {
            JustAnotherGymAppTheme {
                SetInputBottomSheet(
                    row = ActiveSetRow(type = SetType.working, weight = weight, reps = 8),
                    repRange = RepRange(8, 12),
                    variant = null,
                    plateSet = null,
                    darkTheme = false,
                    weightUnit = WeightUnit.kg,
                    isNextUnlogged = true,
                    referenceWeight = weight,
                    bodyWeight = null,
                    onSave = { _, reps, rir, _ ->
                        savedReps = reps
                        savedRir = rir
                    },
                    onDelete = {},
                    onDismiss = {},
                )
            }
        }
        compose.waitForIdle()
    }

    private val saveButton
        get() = compose.onNode(hasText("Speichern & abhaken") and hasClickAction())

    @Test
    fun `the button to save is whole when the inputs do not fit`() {
        openSheet(weight = 60.0)

        saveButton.assertIsDisplayed().assertHeightIsAtLeast(48.dp)
        val layouts = mutableListOf<TextLayoutResult>()
        compose
            .onNodeWithText("Speichern & abhaken", useUnmergedTree = true)
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsActions.GetTextLayoutResult)
            ?.action
            ?.invoke(layouts)
        val text = layouts.single()
        assertFalse(text.didOverflowHeight)
        assertFalse((0 until text.lineCount).any(text::isLineEllipsized))
    }

    @Test
    fun `reps in reserve can be entered without a column for them`() {
        openSheet(weight = 60.0)

        compose
            .onNode(hasText("RIR") and hasSetTextAction())
            .performScrollTo()
            .performTextInput("2")
        saveButton.performClick()

        assertEquals(2, savedRir)
    }

    private fun assertIsWhole(text: String) {
        val node = compose.onNodeWithText(text, useUnmergedTree = true).fetchSemanticsNode()
        assertEquals(node.size.height.toFloat(), node.boundsInRoot.height, 1f)
    }

    @Test
    fun `the label of the weight is not cut off`() {
        openSheet(weight = 60.0)

        assertIsWhole("Gesamtgewicht (kg)")
    }

    /** A small phone leaves even less height above the keyboard. */
    @Test
    @Config(qualifiers = "de-rDE-w360dp-h290dp-xhdpi")
    fun `the label of the weight is not cut off while entering it on a small phone`() {
        openSheet(weight = 60.0)

        compose.onNode(hasSetTextAction() and hasText("60")).performClick()
        compose.waitForIdle()

        assertIsWhole("Gesamtgewicht (kg)")
        saveButton.assertIsDisplayed().assertHeightIsAtLeast(48.dp)
    }

    @Test
    fun `inputs outside the visible part can be reached by scrolling`() {
        openSheet(weight = 60.0)

        // Scrolling to the chip itself only moves its own row sideways.
        compose.onNodeWithText("RIR").performScrollTo()
        compose
            .onNode(hasText("10") and hasClickAction())
            .performScrollTo()
            .assertIsDisplayed()
            .performClick()
        saveButton.performClick()

        assertEquals(10, savedReps)
    }

    @Test
    fun `a missing weight comes into view when saving`() {
        openSheet(weight = null)
        compose.onNodeWithText("RIR").performScrollTo()

        saveButton.performClick()

        compose
            .onNodeWithText("Gewicht fehlt. 0 geht auch.", useUnmergedTree = true)
            .assertIsDisplayed()
        assertEquals(null, savedReps)
    }

    /** The height gives the inputs as much space as a screen of 720 x 1280 with its keyboard. */
    @Test
    @Config(qualifiers = "de-rDE-w360dp-h317dp-xhdpi")
    fun `the label and the message of a missing weight are whole on a small phone`() {
        openSheet(weight = null)

        saveButton.performClick()
        compose.waitForIdle()

        assertIsWhole("Gesamtgewicht (kg)")
        assertIsWhole("Gewicht fehlt. 0 geht auch.")
    }

    @Test
    fun `a screen reader gets the message from the field`() {
        openSheet(weight = null)

        saveButton.performClick()

        compose
            .onNode(hasSetTextAction() and hasText("Gesamtgewicht (kg)"))
            .assert(
                SemanticsMatcher.expectValue(
                    SemanticsProperties.Error,
                    "Gewicht fehlt. 0 geht auch.",
                )
            )
    }
}
