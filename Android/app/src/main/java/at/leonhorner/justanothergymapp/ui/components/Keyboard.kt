package at.leonhorner.justanothergymapp.ui.components

import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusManager
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.PointerInputScope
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
    return this.pointerInput(closeOnScroll) { closeOnScroll.trackFinger(this) }
        .nestedScroll(closeOnScroll)
        .pointerInput(focusManager) { detectTapGestures { focusManager.clearFocus() } }
}

private class CloseKeyboardOnScroll(private val focusManager: FocusManager) :
    NestedScrollConnection {
    private var isFingerMoving = false

    /** Sees every touch before the list does, and leaves it to the list. */
    suspend fun trackFinger(scope: PointerInputScope) = scope.awaitEachGesture {
        try {
            val start =
                awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial).position
            do {
                val event = awaitPointerEvent(PointerEventPass.Initial)
                if (
                    event.changes.any {
                        (it.position - start).getDistance() >= viewConfiguration.touchSlop
                    }
                )
                    isFingerMoving = true
            } while (event.changes.any { it.pressed })
        } finally {
            isFingerMoving = false
        }
    }

    override fun onPreScroll(available: Offset, source: NestedScrollSource): Offset {
        // Compose also reports the scrolling that brings a focused field above the keyboard as user
        // input.
        if (isFingerMoving && source == NestedScrollSource.UserInput && available.y != 0f)
            focusManager.clearFocus()
        return Offset.Zero
    }
}
