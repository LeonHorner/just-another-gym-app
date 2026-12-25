package at.leonhorner.justanothergymapp.ui.components

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.MutableTransitionState
import androidx.compose.animation.fadeIn
import androidx.compose.animation.slideInVertically
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.clearAndSetSemantics

private class FullScreenEntry(val content: @Composable () -> Unit)

private class FullScreenHostState {
    val entries = mutableStateListOf<FullScreenEntry>()
}

private val LocalFullScreenHost =
    staticCompositionLocalOf<FullScreenHostState> {
        error("GymFullScreen needs a FullScreenHost")
    }

/**
 * Draws every [GymFullScreen] above [content] in the window of the activity.
 *
 * Dialog windows are not used for full-screen content: some devices place them below the status bar
 * with the height of the whole screen, which cuts off the bar at the bottom.
 */
@Composable
fun FullScreenHost(content: @Composable () -> Unit) {
    val host = remember { FullScreenHostState() }
    CompositionLocalProvider(LocalFullScreenHost provides host) {
        Box(modifier = Modifier.fillMaxSize()) {
            Layer(isCovered = host.entries.isNotEmpty(), content = content)
            host.entries.forEachIndexed { index, entry ->
                key(entry) {
                    Layer(isCovered = index < host.entries.lastIndex, content = entry.content)
                }
            }
        }
    }
}

/** Covered layers stay composed to keep their state, but TalkBack must not reach them. */
@Composable
private fun Layer(isCovered: Boolean, content: @Composable () -> Unit) {
    Box(
        modifier =
            Modifier.fillMaxSize()
                .then(if (isCovered) Modifier.clearAndSetSemantics {} else Modifier)
    ) {
        content()
    }
}

/**
 * Shows [content] on the whole screen, above everything that is already open, while it is composed.
 */
@Composable
fun GymFullScreen(onBack: () -> Unit, content: @Composable () -> Unit) {
    val host = LocalFullScreenHost.current
    val focusManager = LocalFocusManager.current
    val currentOnBack by rememberUpdatedState(onBack)
    val currentContent by rememberUpdatedState(content)
    DisposableEffect(host) {
        focusManager.clearFocus()
        val entry = FullScreenEntry {
            val visibility = remember { MutableTransitionState(false).apply { targetState = true } }
            BackHandler { currentOnBack() }
            AnimatedVisibility(visibility, enter = fadeIn() + slideInVertically { it / 12 }) {
                Surface(
                    modifier = Modifier.fillMaxSize(),
                    color = MaterialTheme.colorScheme.background,
                ) {
                    currentContent()
                }
            }
        }
        host.entries.add(entry)
        onDispose { host.entries.remove(entry) }
    }
}
