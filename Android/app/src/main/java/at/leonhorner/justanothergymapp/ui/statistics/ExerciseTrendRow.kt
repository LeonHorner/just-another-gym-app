package at.leonhorner.justanothergymapp.ui.statistics

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.statistics.TrendMetric
import at.leonhorner.justanothergymapp.core.statistics.VariantTrend
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStoreState
import at.leonhorner.justanothergymapp.ui.components.GymChevron
import at.leonhorner.justanothergymapp.ui.components.ageText
import at.leonhorner.justanothergymapp.ui.theme.GymThemeTokens
import java.time.Instant

/**
 * Name and latest values of a variant with its development in the last 12 weeks.
 *
 * @param now Shows when the variant was trained last instead of its top set.
 */
@Composable
fun ExerciseTrendRow(
    state: GymStoreState,
    trend: VariantTrend,
    isStagnating: Boolean,
    darkTheme: Boolean,
    onClick: () -> Unit,
    now: Instant? = null,
) {
    val variant = state.snapshot.variants.firstOrNull { it.id == trend.variantId }
    val detail =
        if (now != null) {
            ageText(trend.lastTrainedAt, now)
        } else {
            val weight =
                AppFormatting.formatWeight(
                    trend.topSetWeight,
                    variant?.weightKind ?: WeightKind.absolute,
                    state.weightUnit,
                )
            "$weight × ${trend.topSetReps}"
        }
    val details =
        listOfNotNull(
                variant?.let { AppFormatting.variantName(it, AppFormatting.isGermanLocale()) },
                detail,
            )
            .joinToString(" · ")
    val isLargeFont = LocalDensity.current.fontScale >= 1.5f
    val rowModifier =
        Modifier.fillMaxWidth()
            .clickable(role = Role.Button, onClick = onClick)
            .heightIn(min = 56.dp)
            .padding(horizontal = 16.dp, vertical = 10.dp)
    val names =
        @Composable { modifier: Modifier ->
            Column(modifier = modifier) {
                Text(
                    state.snapshot.exerciseName(variant?.exerciseId),
                    style = MaterialTheme.typography.bodyLarge,
                )
                Text(
                    details,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                if (isLargeFont) Development(state, trend, isStagnating, darkTheme)
            }
        }
    Row(
        modifier = rowModifier,
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        names(Modifier.weight(1f))
        if (!isLargeFont) {
            Sparkline(trend.values, Modifier.size(width = 52.dp, height = 24.dp))
            Box(
                modifier = Modifier.widthIn(min = 72.dp),
                contentAlignment = Alignment.CenterEnd,
            ) {
                Development(state, trend, isStagnating, darkTheme)
            }
        }
        GymChevron()
    }
}

@Composable
private fun Development(
    state: GymStoreState,
    trend: VariantTrend,
    isStagnating: Boolean,
    darkTheme: Boolean,
) {
    val change = trendChangeText(trend, state.weightUnit)
    if (isStagnating) {
        val color =
            if (darkTheme) GymThemeTokens.WarningTextDark else GymThemeTokens.WarningTextLight
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Icon(
                Icons.Filled.Warning,
                contentDescription = null,
                tint = color,
                modifier = Modifier.size(14.dp),
            )
            Text(
                stringResource(R.string.stats_stagnation),
                style = MaterialTheme.typography.labelSmall,
                color = color,
            )
        }
    } else if (change != null) {
        val inPeriod = stringResource(R.string.body_weight_change_12, change)
        val spoken =
            if (trend.metric == TrendMetric.Estimated1RM) {
                "${stringResource(R.string.stats_metric_1rm)} $inPeriod"
            } else {
                inPeriod
            }
        Text(
            change,
            style = MaterialTheme.typography.labelLarge,
            modifier = Modifier.semantics { contentDescription = spoken },
        )
    }
}

/**
 * Development of a variant, for example "+2.5 kg" or "+2 reps". `null` without two sessions to
 * compare.
 */
@Composable
fun trendChangeText(trend: VariantTrend, unit: WeightUnit): String? =
    trend.change?.let { change ->
        if (trend.metric == TrendMetric.Reps) {
            stringResource(R.string.stats_reps_format, AppFormatting.formatSigned(change))
        } else {
            AppFormatting.formatWeightChange(change, unit)
        }
    }

/** Line without axes. The numbers next to it say the same, so TalkBack skips it. */
@Composable
private fun Sparkline(values: List<Double>, modifier: Modifier = Modifier) {
    val color = MaterialTheme.colorScheme.primary
    Canvas(modifier = modifier) {
        val inset = 3.dp.toPx()
        val width = size.width - 2 * inset
        val height = size.height - 2 * inset
        val points =
            sparklinePoints(values).map { Offset(inset + it.x * width, inset + it.y * height) }
        val last = points.lastOrNull() ?: return@Canvas
        val path =
            Path().apply {
                moveTo(points.first().x, points.first().y)
                points.drop(1).forEach { lineTo(it.x, it.y) }
            }
        drawPath(
            path,
            color,
            style = Stroke(width = 2.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round),
        )
        drawCircle(color, radius = inset, center = last)
    }
}

/**
 * Points between 0 and 1 from left to right, with the highest value at the top. Equal values lie in
 * the middle.
 */
internal fun sparklinePoints(values: List<Double>): List<Offset> {
    val highest = values.maxOrNull() ?: return emptyList()
    val range = highest - values.min()
    return values.mapIndexed { index, value ->
        Offset(
            x = if (values.size > 1) index.toFloat() / (values.size - 1) else 1f,
            y = if (range > 0) ((highest - value) / range).toFloat() else 0.5f,
        )
    }
}
