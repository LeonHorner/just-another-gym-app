package at.leonhorner.justanothergymapp.ui.components

import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.LocalTextStyle
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp

private const val MAX_BAR_FONT_SCALE = 1.3f

/**
 * Limits how far text in a bar grows. Bars have a fixed height and short labels, so the largest
 * font sizes would cut them off. The content of the screens still follows the full font size.
 */
@Composable
fun BarFontScale(content: @Composable () -> Unit) {
    val density = LocalDensity.current
    CompositionLocalProvider(
        LocalDensity provides
            Density(density.density, density.fontScale.coerceAtMost(MAX_BAR_FONT_SCALE)),
        content = content,
    )
}

/** Title of a top bar, usually in one line. It shrinks before it is cut off. */
@Composable
fun BarTitle(title: String, maxLines: Int = 1) {
    BarFontScale {
        val style = LocalTextStyle.current
        BasicText(
            text = title,
            style =
                style.copy(
                    color = LocalContentColor.current,
                    // The line height follows a font that shrinks, so that two lines fit in the
                    // bar.
                    lineHeight = if (maxLines > 1) 1.2.em else style.lineHeight,
                ),
            maxLines = maxLines,
            overflow = TextOverflow.Ellipsis,
            autoSize = TextAutoSize.StepBased(minFontSize = 14.sp, maxFontSize = style.fontSize),
        )
    }
}
