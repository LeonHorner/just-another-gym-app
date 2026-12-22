package at.leonhorner.justanothergymapp.ui.components

import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusManager
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalFocusManager

/**
 * Closes the keyboard on a tap on an empty area and when the user scrolls vertically.
 *
 * Every dialog has its own window, so this is applied to the content of each screen and sheet with
 * text fields. Single-line fields additionally offer the "Done" key of the keyboard.
 */
@Composable
fun Modifier.dismissesKeyboard(): Modifier {
    val focusManager = LocalFocusManager.current
    val closeOnScroll = remember(focusManager) { CloseKeyboardOnScroll(focusManager) }
    return nestedScroll(closeOnScroll).pointerInput(focusManager) {
        detectTapGestures { focusManager.clearFocus() }
    }
}

private class CloseKeyboardOnScroll(private val focusManager: FocusManager) : NestedScrollConnection {
    override fun onPreScroll(available: Offset, source: NestedScrollSource): Offset {
        // Scrolling that brings a focused field into view is not user input and must keep the keyboard.
        if (source == NestedScrollSource.UserInput && available.y != 0f) focusManager.clearFocus()
        return Offset.Zero
    }
}
