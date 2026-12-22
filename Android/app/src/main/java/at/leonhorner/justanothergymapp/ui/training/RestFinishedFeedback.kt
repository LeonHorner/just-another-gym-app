package at.leonhorner.justanothergymapp.ui.training

import android.content.Context
import android.media.AudioAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.provider.Settings
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext

private const val PULSE_COUNT = 3
private const val PULSE_HALF_MILLIS = 250
private const val PULSE_SCALE = 1.04f

/** Clearly noticeable triple pulse played when a rest ends while the app is open. */
fun vibrateRestFinished(context: Context) {
    val vibrator = context.getSystemService(Vibrator::class.java) ?: return
    val effect = VibrationEffect.createWaveform(longArrayOf(0, 250, 150, 250, 150, 400), -1)
    // A rest timer behaves like an alarm clock: it also vibrates while the phone is silent.
    val attributes = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build()
    @Suppress("DEPRECATION") // The replacement needs API 33.
    vibrator.vibrate(effect, attributes)
}

/** True when animations are turned off in the system settings. */
@Composable
fun rememberReduceMotion(): Boolean {
    val resolver = LocalContext.current.contentResolver
    return remember(resolver) {
        Settings.Global.getFloat(resolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f
    }
}

/** Pulses a few times when [active] becomes true. Without animations the content stays static. */
fun Modifier.attentionPulse(active: Boolean): Modifier = composed {
    val reduceMotion = rememberReduceMotion()
    val scale = remember { Animatable(1f) }
    LaunchedEffect(active, reduceMotion) {
        scale.snapTo(1f)
        if (active && !reduceMotion) {
            repeat(PULSE_COUNT) {
                scale.animateTo(PULSE_SCALE, tween(PULSE_HALF_MILLIS))
                scale.animateTo(1f, tween(PULSE_HALF_MILLIS))
            }
        }
    }
    graphicsLayer {
        scaleX = scale.value
        scaleY = scale.value
    }
}
