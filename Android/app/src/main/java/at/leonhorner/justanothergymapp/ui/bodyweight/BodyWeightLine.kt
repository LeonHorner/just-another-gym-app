package at.leonhorner.justanothergymapp.ui.bodyweight

import androidx.compose.foundation.Canvas
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.BodyWeightEntry
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

/**
 * Line through [entries], oldest first, placed by date. The lowest weight is at the bottom edge.
 */
@Composable
internal fun BodyWeightLine(
    entries: List<BodyWeightEntry>,
    showsPoints: Boolean,
    modifier: Modifier = Modifier,
) {
    val lineColor = MaterialTheme.colorScheme.primary
    val gridColor = MaterialTheme.colorScheme.outline.copy(alpha = 0.25f)
    Canvas(modifier = modifier) {
        if (entries.isEmpty()) return@Canvas
        val padding = 6.dp.toPx()
        val start = entries.first().measuredAt.epochSecond
        val duration = (entries.last().measuredAt.epochSecond - start).coerceAtLeast(1)
        val lowest = entries.minOf { it.weight }
        val range = entries.maxOf { it.weight } - lowest
        val width = size.width - 2 * padding
        val height = size.height - 2 * padding
        val points = entries.map { entry ->
            val x =
                if (entries.size == 1) 0.5f
                else (entry.measuredAt.epochSecond - start).toFloat() / duration
            val y = if (range < 0.05) 0.5f else ((entry.weight - lowest) / range).toFloat()
            Offset(padding + x * width, padding + (1 - y) * height)
        }
        if (showsPoints) {
            listOf(0f, 0.5f, 1f).forEach { fraction ->
                val y = padding + fraction * height
                drawLine(gridColor, Offset(0f, y), Offset(size.width, y), strokeWidth = 1.dp.toPx())
            }
        }
        val path =
            Path().apply {
                moveTo(points.first().x, points.first().y)
                points.drop(1).forEach { lineTo(it.x, it.y) }
            }
        drawPath(
            path,
            lineColor,
            style = Stroke(2.5.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round),
        )
        if (showsPoints) {
            points.forEach { drawCircle(lineColor, radius = 3.5.dp.toPx(), center = it) }
        } else {
            drawCircle(lineColor, radius = 4.dp.toPx(), center = points.last())
        }
    }
}

/** "Today" or the date. */
@Composable
internal fun bodyWeightDay(measuredAt: Instant, now: Instant): String {
    val zone = ZoneId.systemDefault()
    val day = measuredAt.atZone(zone).toLocalDate()
    return if (day == now.atZone(zone).toLocalDate()) {
        stringResource(R.string.body_weight_today)
    } else {
        DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).format(day)
    }
}
