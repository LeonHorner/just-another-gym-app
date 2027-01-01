package at.leonhorner.justanothergymapp.ui.statistics

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.PushPin
import androidx.compose.material.icons.outlined.PushPin
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.statistics.StatisticsEngine
import at.leonhorner.justanothergymapp.core.statistics.TrendMetric
import at.leonhorner.justanothergymapp.core.statistics.VariantProgressPoint
import at.leonhorner.justanothergymapp.core.statistics.VariantTrend
import at.leonhorner.justanothergymapp.core.statistics.trendMetric
import at.leonhorner.justanothergymapp.core.statistics.variantTrends
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.GymStoreState
import at.leonhorner.justanothergymapp.ui.components.ChartDateAxis
import at.leonhorner.justanothergymapp.ui.components.GymFilterChip
import at.leonhorner.justanothergymapp.ui.components.GymFullScreenSheet
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymSegmentedSelector
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.UUID
import kotlin.math.abs
import kotlin.math.max

private enum class ProgressMetric(val labelId: Int) {
    ESTIMATED_1RM(R.string.stats_metric_1rm),
    TOP_SET_WEIGHT(R.string.stats_metric_top_set),
    ASSISTANCE(R.string.stats_metric_top_set),
    REPS(R.string.stats_metric_reps);

    /** A higher value is always better, so assistance is negative. */
    fun value(point: VariantProgressPoint): Double =
        when (this) {
            ESTIMATED_1RM -> point.estimated1RM
            TOP_SET_WEIGHT -> point.topSetWeight
            ASSISTANCE -> 0.0 - point.topSetWeight
            REPS -> point.topSetReps.toDouble()
        }

    fun format(value: Double, unit: WeightUnit): String =
        when (this) {
            ESTIMATED_1RM,
            TOP_SET_WEIGHT -> AppFormatting.formatWeight(value, unit = unit)
            ASSISTANCE -> AppFormatting.formatWeight(abs(value), WeightKind.assisted, unit)
            REPS -> AppFormatting.formatNumber(value)
        }

    companion object {
        fun options(metric: TrendMetric): List<ProgressMetric> =
            when (metric) {
                TrendMetric.Estimated1RM -> listOf(ESTIMATED_1RM, TOP_SET_WEIGHT)
                TrendMetric.Assistance -> listOf(ASSISTANCE)
                TrendMetric.Reps -> listOf(REPS)
            }
    }
}

/** Progress and records of one variant, with the button that pins it to the statistics tab. */
@Composable
fun VariantStatisticsSheet(
    store: GymStore,
    variantId: UUID,
    darkTheme: Boolean,
    onDismiss: () -> Unit,
) {
    val state by store.state.collectAsState()
    val variant = state.snapshot.variants.firstOrNull { it.id == variantId }
    val title =
        variant?.let { state.snapshot.variantTitle(it) }
            ?: stringResource(R.string.stats_exercise_fallback)
    val kind = variant?.weightKind ?: WeightKind.absolute
    val points =
        remember(state, variantId) {
            StatisticsEngine.progress(variantId, state.snapshot.sessions, kind)
        }
    val trend =
        remember(state, variantId) {
            state.variantTrends(store.now()).firstOrNull { it.variantId == variantId }
        }
    val stagnating =
        remember(state, variantId) {
            state.stagnatingVariants().filter { it.variantId == variantId }
        }
    val isPinned = variantId in state.pinnedVariantIds

    GymFullScreenSheet(
        title = title,
        titleMaxLines = 2,
        onDismiss = onDismiss,
        actions = {
            IconButton(onClick = { store.setPinned(!isPinned, variantId) }) {
                Icon(
                    if (isPinned) Icons.Filled.PushPin else Icons.Outlined.PushPin,
                    contentDescription =
                        stringResource(if (isPinned) R.string.stats_unpin else R.string.stats_pin),
                    tint =
                        if (isPinned) MaterialTheme.colorScheme.primary
                        else MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        },
    ) { innerPadding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize().padding(innerPadding),
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            if (stagnating.isNotEmpty()) {
                item(key = "stagnation") { StagnationNotice(state, stagnating, darkTheme) }
            }
            if (points.isEmpty()) {
                item(key = "empty") {
                    GymSectionCard {
                        Text(
                            stringResource(R.string.stats_no_sets_logged),
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
            } else {
                item(key = "progress") {
                    ProgressCard(title, points, kind, trend, state.weightUnit)
                }
                item(key = "records") { RecordsCard(state, variantId) }
            }
        }
    }
}

@Composable
private fun ProgressCard(
    title: String,
    points: List<VariantProgressPoint>,
    kind: WeightKind,
    trend: VariantTrend?,
    unit: WeightUnit,
) {
    val resources = LocalResources.current
    val dateFormatter = remember {
        DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withZone(ZoneId.systemDefault())
    }
    var showsTable by remember { mutableStateOf(false) }
    var selectedMetric by remember { mutableStateOf(ProgressMetric.ESTIMATED_1RM) }
    var selectedIndex by remember { mutableStateOf<Int?>(null) }
    val metrics = ProgressMetric.options(StatisticsEngine.trendMetric(points, kind))
    val metric = if (selectedMetric in metrics) selectedMetric else metrics.first()

    fun summary(point: VariantProgressPoint): String {
        val weight = AppFormatting.formatWeightNumber(point.topSetWeight, unit)
        return when (metric) {
            ProgressMetric.ESTIMATED_1RM,
            ProgressMetric.TOP_SET_WEIGHT -> {
                val oneRM = AppFormatting.formatWeightNumber(point.estimated1RM, unit)
                "$weight × ${point.topSetReps} · 1RM $oneRM"
            }
            ProgressMetric.ASSISTANCE -> "−$weight × ${point.topSetReps}"
            ProgressMetric.REPS ->
                resources.getString(R.string.stats_reps_format, "${point.topSetReps}")
        }
    }

    GymSectionCard {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                stringResource(R.string.stats_progress_title),
                style = MaterialTheme.typography.titleMedium,
                modifier = Modifier.semantics { heading() },
            )
            GymFilterChip(
                selected = showsTable,
                onClick = { showsTable = !showsTable },
                label = { Text(stringResource(R.string.stats_table_toggle)) },
            )
        }
        if (metrics.size > 1) {
            Spacer(Modifier.height(8.dp))
            GymSegmentedSelector(
                options = metrics,
                selected = metric,
                labelFor = { resources.getString(it.labelId) },
                onSelect = { selectedMetric = it },
            )
        }
        Spacer(Modifier.height(12.dp))
        LatestValue(points.last(), metric, trend, unit)
        Spacer(Modifier.height(12.dp))
        if (showsTable) {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                points.asReversed().forEach { point ->
                    // The values move below the date when both do not fit side by side.
                    FlowRow(
                        modifier = Modifier.fillMaxWidth().semantics(mergeDescendants = true) {},
                        horizontalArrangement = Arrangement.SpaceBetween,
                    ) {
                        Text(
                            dateFormatter.format(point.date),
                            style = MaterialTheme.typography.bodySmall,
                            modifier = Modifier.padding(end = 12.dp),
                        )
                        Text(
                            summary(point),
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
            }
        } else {
            val description = stringResource(R.string.stats_chart_a11y, title, points.size)
            ProgressLineChart(
                points = points,
                values = points.map(metric::value),
                formatValue = { metric.format(it, unit) },
                selectedIndex = selectedIndex,
                onSelectIndex = { selectedIndex = it },
                modifier = Modifier.fillMaxWidth().semantics { contentDescription = description },
            )
            val shown = points.getOrNull(selectedIndex ?: points.lastIndex) ?: points.last()
            Spacer(Modifier.height(8.dp))
            Text(
                "${dateFormatter.format(shown.date)}: ${summary(shown)}",
                style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.Medium),
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

/** The latest value in large, with the development in the last 12 weeks. */
@Composable
private fun LatestValue(
    last: VariantProgressPoint,
    metric: ProgressMetric,
    trend: VariantTrend?,
    unit: WeightUnit,
) {
    val value = metric.format(metric.value(last), unit)
    Column(modifier = Modifier.semantics(mergeDescendants = true) {}) {
        Text(
            when (metric) {
                ProgressMetric.ESTIMATED_1RM -> value
                ProgressMetric.REPS -> stringResource(R.string.stats_reps_format, value)
                else -> "$value × ${last.topSetReps}"
            },
            style = MaterialTheme.typography.headlineMedium.copy(fontWeight = FontWeight.Bold),
        )
        // The change belongs to the metric of the trend, which is not the weight of the top set.
        val change = trend?.let { trendChangeText(it, unit) }
        if (change != null && metric != ProgressMetric.TOP_SET_WEIGHT) {
            Text(
                stringResource(R.string.body_weight_change_12, change),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

@Composable
private fun RecordsCard(state: GymStoreState, variantId: UUID) {
    val records =
        remember(state, variantId) {
            StatisticsEngine.records(variantId, state.snapshot.sessions)
        }
    GymSectionCard {
        Text(
            stringResource(R.string.stats_records_title),
            style = MaterialTheme.typography.titleMedium,
            modifier = Modifier.semantics { heading() },
        )
        Spacer(Modifier.height(10.dp))
        if (records != null) {
            val unit = state.weightUnit.rawValue
            RecordRow(
                label = stringResource(R.string.stats_record_best_weight),
                value =
                    "${AppFormatting.formatWeightNumber(records.bestWeight, state.weightUnit)} $unit × ${records.bestWeightReps}",
            )
            Spacer(Modifier.height(6.dp))
            RecordRow(
                label = stringResource(R.string.stats_record_best_reps),
                value =
                    "${records.bestRepsAtWeight.reps} × ${AppFormatting.formatWeightNumber(records.bestRepsAtWeight.weight, state.weightUnit)} $unit",
            )
            Spacer(Modifier.height(6.dp))
            RecordRow(
                label = stringResource(R.string.stats_record_best_1rm),
                value =
                    "${AppFormatting.formatWeightNumber(records.bestEstimated1RM, state.weightUnit)} $unit",
            )
        } else {
            Text(
                text = stringResource(R.string.stats_records_empty),
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

@Composable
private fun RecordRow(
    label: String,
    value: String,
) {
    // The value moves below the label when both do not fit side by side.
    FlowRow(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        Text(
            text = label,
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.padding(end = 16.dp),
        )
        Text(
            text = value,
            style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold),
        )
    }
}

@Composable
private fun ProgressLineChart(
    points: List<VariantProgressPoint>,
    values: List<Double>,
    formatValue: (Double) -> String,
    selectedIndex: Int?,
    onSelectIndex: (Int) -> Unit,
    modifier: Modifier = Modifier,
) {
    val rawMin = values.minOrNull() ?: 0.0
    val rawMax = values.maxOrNull() ?: 1.0
    val span = if (abs(rawMax - rawMin) < 0.001) max(1.0, rawMax * 0.1) else (rawMax - rawMin)
    val minVal = rawMin - span * 0.12
    val maxVal = rawMax + span * 0.12
    val primaryColor = MaterialTheme.colorScheme.primary
    val gridColor = MaterialTheme.colorScheme.outline.copy(alpha = 0.25f)
    val surfaceColor = MaterialTheme.colorScheme.surface

    Row(modifier = modifier) {
        Column(
            modifier = Modifier.height(190.dp).padding(end = 6.dp, top = 4.dp, bottom = 4.dp),
            verticalArrangement = Arrangement.SpaceBetween,
            horizontalAlignment = Alignment.End,
        ) {
            Text(
                text = formatValue(rawMax),
                style = MaterialTheme.typography.labelSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Text(
                text = formatValue(rawMin),
                style = MaterialTheme.typography.labelSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        Column(modifier = Modifier.weight(1f)) {
            Canvas(
                modifier =
                    Modifier.fillMaxWidth().height(190.dp).pointerInput(points) {
                        detectTapGestures { offset ->
                            if (points.isEmpty()) return@detectTapGestures
                            val pad = 16f
                            val usableWidth = (size.width - pad * 2f).coerceAtLeast(1f)
                            val idx =
                                if (points.size == 1) {
                                    0
                                } else {
                                    points.indices.minByOrNull { i ->
                                        val x =
                                            pad + (i.toFloat() / (points.size - 1)) * usableWidth
                                        abs(offset.x - x)
                                    } ?: 0
                                }
                            onSelectIndex(idx)
                        }
                    }
            ) {
                val padX = 16f
                val padY = 16f
                val usableW = (size.width - padX * 2f).coerceAtLeast(1f)
                val usableH = (size.height - padY * 2f).coerceAtLeast(1f)

                // Horizontal reference lines
                listOf(0f, 0.5f, 1f).forEach { frac ->
                    val y = padY + frac * usableH
                    drawLine(
                        color = gridColor,
                        start = Offset(padX, y),
                        end = Offset(size.width - padX, y),
                        strokeWidth = 1.5f,
                    )
                }

                val coords = values.mapIndexed { idx, v ->
                    val x =
                        if (values.size == 1) {
                            size.width / 2f
                        } else {
                            padX + (idx.toFloat() / (values.size - 1)) * usableW
                        }
                    val normY = ((v - minVal) / (maxVal - minVal)).toFloat().coerceIn(0f, 1f)
                    val y = padY + (1f - normY) * usableH
                    Offset(x, y)
                }

                if (coords.size >= 2) {
                    val path =
                        Path().apply {
                            moveTo(coords.first().x, coords.first().y)
                            for (i in 1 until coords.size) {
                                lineTo(coords[i].x, coords[i].y)
                            }
                        }
                    drawPath(
                        path = path,
                        color = primaryColor,
                        style = Stroke(width = 5f, cap = StrokeCap.Round, join = StrokeJoin.Round),
                    )
                }

                coords.forEachIndexed { idx, pt ->
                    val isSelected =
                        selectedIndex == idx || (selectedIndex == null && idx == coords.lastIndex)
                    if (isSelected) {
                        drawCircle(
                            color = primaryColor.copy(alpha = 0.22f),
                            radius = 14f,
                            center = pt,
                        )
                        drawCircle(color = primaryColor, radius = 7.5f, center = pt)
                    } else {
                        drawCircle(color = primaryColor, radius = 5.5f, center = pt)
                        drawCircle(color = surfaceColor, radius = 2.5f, center = pt)
                    }
                }
            }
            if (points.isNotEmpty()) ChartDateAxis(points.first().date, points.last().date)
        }
    }
}
