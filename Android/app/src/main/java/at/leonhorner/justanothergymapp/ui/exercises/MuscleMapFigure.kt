package at.leonhorner.justanothergymapp.ui.exercises

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.MuscleMap
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.ui.theme.GymThemeTokens

/**
 * The trained muscles on a figure from both sides, with their names below or, if [isCompact],
 * beside it.
 */
@Composable
fun TrainedMuscles(
    primary: Collection<String>,
    secondary: Collection<String>,
    isCompact: Boolean = false,
) {
    // Large text needs the whole width.
    if (isCompact && LocalDensity.current.fontScale < 1.5f) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(16.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            MuscleFigures(primary, secondary, Modifier.width(180.dp))
            MuscleLegend(primary, secondary, Modifier.weight(1f))
        }
    } else {
        Column(
            modifier = Modifier.fillMaxWidth(),
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            MuscleFigures(primary, secondary, Modifier.fillMaxWidth())
            MuscleLegend(primary, secondary)
        }
    }
}

@Composable
fun secondaryMuscleColor(): Color =
    if (isDarkTheme()) GymThemeTokens.MuscleSecondaryDark else GymThemeTokens.MuscleSecondaryLight

@Composable
private fun isDarkTheme(): Boolean = MaterialTheme.colorScheme.background.luminance() < 0.5f

/**
 * The body from the front and the back with the trained muscles in color. TalkBack skips it, so the
 * muscles must also be named next to it. As a thumbnail it has no captions and needs a width.
 */
@Composable
fun MuscleFigures(
    primary: Collection<String>,
    secondary: Collection<String>,
    modifier: Modifier = Modifier,
    isThumbnail: Boolean = false,
) {
    val isDark = isDarkTheme()
    val primaryColor = MaterialTheme.colorScheme.primary
    val secondaryColor = secondaryMuscleColor()
    val color = { muscle: String ->
        when (muscle) {
            in primary -> primaryColor
            in secondary -> secondaryColor
            else -> if (isDark) GymThemeTokens.MuscleIdleDark else GymThemeTokens.MuscleIdleLight
        }
    }
    Row(
        modifier = modifier.clearAndSetSemantics {},
        horizontalArrangement =
            Arrangement.spacedBy(if (isThumbnail) 4.dp else 8.dp, Alignment.CenterHorizontally),
    ) {
        Figure(
            MuscleMap.bundled.front,
            stringResource(R.string.muscles_front).takeUnless { isThumbnail },
            isDark,
            color,
            Modifier.weight(1f, fill = false),
        )
        Figure(
            MuscleMap.bundled.back,
            stringResource(R.string.muscles_back).takeUnless { isThumbnail },
            isDark,
            color,
            Modifier.weight(1f, fill = false),
        )
    }
}

@Composable
private fun MuscleLegend(
    primary: Collection<String>,
    secondary: Collection<String>,
    modifier: Modifier = Modifier,
) {
    Column(modifier = modifier, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        MuscleNames(
            stringResource(R.string.exercises_primary_muscles),
            primary,
            MaterialTheme.colorScheme.primary,
        )
        MuscleNames(
            stringResource(R.string.exercises_secondary_muscles),
            secondary,
            secondaryMuscleColor(),
        )
    }
}

@Composable
private fun Figure(
    side: MuscleMap.Side,
    label: String?,
    isDark: Boolean,
    color: (muscle: String) -> Color,
    modifier: Modifier,
) {
    val map = MuscleMap.bundled
    val body = remember(side) { PathParser().parsePathString(side.body).toPath() }
    val muscles =
        remember(side) {
            side.muscles.mapValues { PathParser().parsePathString(it.value).toPath() }
        }
    val bodyColor = if (isDark) GymThemeTokens.MuscleBodyDark else GymThemeTokens.MuscleBodyLight
    Column(modifier = modifier.widthIn(max = 160.dp)) {
        Canvas(modifier = Modifier.fillMaxWidth().aspectRatio(map.width / map.height)) {
            scale(size.width / map.width, pivot = Offset.Zero) {
                drawPath(body, bodyColor)
                muscles.forEach { (muscle, outline) -> drawPath(outline, color(muscle)) }
            }
        }
        if (label != null) {
            Text(
                text = label,
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                textAlign = TextAlign.Center,
                modifier = Modifier.fillMaxWidth(),
            )
        }
    }
}

@Composable
private fun MuscleNames(title: String, muscles: Collection<String>, color: Color) {
    if (muscles.isEmpty()) return
    val isGerman = AppFormatting.isGermanLocale()
    Row(
        modifier = Modifier.fillMaxWidth().semantics(mergeDescendants = true) {},
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        MuscleSwatch(color, Modifier.padding(top = 4.dp))
        Column {
            Text(
                text = title,
                style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
            )
            Text(
                text = muscles.joinToString(", ") { AppFormatting.localizedMuscle(it, isGerman) },
                style = MaterialTheme.typography.bodyMedium,
            )
        }
    }
}

/** The color of a kind of muscle, next to its name. */
@Composable
fun MuscleSwatch(color: Color, modifier: Modifier = Modifier) {
    Box(modifier = modifier.size(12.dp).background(color, RoundedCornerShape(4.dp)))
}
