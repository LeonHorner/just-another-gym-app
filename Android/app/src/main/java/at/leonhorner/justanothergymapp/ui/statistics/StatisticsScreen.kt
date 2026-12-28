package at.leonhorner.justanothergymapp.ui.statistics

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ShowChart
import androidx.compose.material.icons.filled.ArrowDropDown
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.progression.ProgressionOptions
import at.leonhorner.justanothergymapp.core.statistics.StatisticsEngine
import at.leonhorner.justanothergymapp.core.statistics.StatisticsPeriod
import at.leonhorner.justanothergymapp.core.statistics.VariantProgressPoint
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.lastTrainedVariantId
import at.leonhorner.justanothergymapp.data.variantOptions
import at.leonhorner.justanothergymapp.training.trainingDayName
import at.leonhorner.justanothergymapp.ui.bodyweight.BodyWeightCard
import at.leonhorner.justanothergymapp.ui.bodyweight.LocalTracksBodyWeight
import at.leonhorner.justanothergymapp.ui.components.ChartDateAxis
import at.leonhorner.justanothergymapp.ui.components.GymEmptyStateCard
import at.leonhorner.justanothergymapp.ui.components.GymFilterChip
import at.leonhorner.justanothergymapp.ui.components.GymOutlinedButton
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymSectionDivider
import at.leonhorner.justanothergymapp.ui.components.GymSegmentedSelector
import at.leonhorner.justanothergymapp.ui.components.VariantPickerSheet
import at.leonhorner.justanothergymapp.ui.theme.GymThemeTokens
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.UUID
import kotlin.math.abs
import kotlin.math.max

private enum class ProgressMetric {
    ESTIMATED_1RM,
    TOP_SET_WEIGHT,
}

/** Statistics tab powered exclusively by `core.statistics.StatisticsEngine` and Compose Canvas. */
@Composable
fun StatisticsScreen(
    store: GymStore,
    darkTheme: Boolean = isSystemInDarkTheme(),
) {
    val state by store.state.collectAsState()
    val tracksBodyWeight = LocalTracksBodyWeight.current
    val resources = LocalResources.current
    val isGerman = AppFormatting.isGermanLocale()
    val zoneId = remember { ZoneId.systemDefault() }
    val shortDateFormatter = remember {
        DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withZone(zoneId)
    }

    var period by remember { mutableStateOf(StatisticsPeriod.fourWeeks) }
    var selectedVariantId by remember { mutableStateOf<UUID?>(null) }
    var metric by remember { mutableStateOf(ProgressMetric.ESTIMATED_1RM) }
    var showDataTable by remember { mutableStateOf(false) }
    var showVariantPicker by remember { mutableStateOf(false) }
    var selectedPointIndex by remember { mutableStateOf<Int?>(null) }

    val snapshot = state.snapshot
    val warningBg = if (darkTheme) GymThemeTokens.WarningBgDark else GymThemeTokens.WarningBgLight
    val warningFg =
        if (darkTheme) GymThemeTokens.WarningTextDark else GymThemeTokens.WarningTextLight

    if (snapshot.sessions.isEmpty()) {
        Column(modifier = Modifier.fillMaxSize().padding(start = 16.dp, end = 16.dp, top = 8.dp)) {
            BodyWeightCard(store)
            Box(
                modifier = Modifier.weight(1f).fillMaxWidth(),
                contentAlignment = Alignment.Center,
            ) {
                GymEmptyStateCard(
                    icon = Icons.AutoMirrored.Filled.ShowChart,
                    title = stringResource(R.string.stats_empty_title),
                    subtitle = stringResource(R.string.stats_empty_subtitle),
                )
            }
        }
        return
    }

    val now = store.now()
    val frequencySummary =
        remember(snapshot.sessions, state.activePlanId, snapshot.plans, now) {
            StatisticsEngine.frequency(
                sessions = snapshot.sessions,
                activePlanVersion = state.activePlan?.latestVersion,
                now = now,
                zoneId = zoneId,
                period = StatisticsPeriod.twelveWeeks,
            )
        }
    val muscleVolumes =
        remember(snapshot.sessions, snapshot.variants, snapshot.exercises, period, now) {
            StatisticsEngine.muscleVolume(
                sessions = snapshot.sessions,
                variants = snapshot.variants,
                exercises = snapshot.exercises,
                period = period,
                now = now,
                zoneId = zoneId,
            )
        }
    val stagnating =
        remember(
            snapshot.variants,
            snapshot.sessions,
            state.activePlanId,
            snapshot.plans,
            state.suggestsWeights,
            state.progressionOptions,
        ) {
            StatisticsEngine.stagnatingVariants(
                variants = snapshot.variants,
                sessions = snapshot.sessions,
                currentTrainingDays = state.activePlan?.latestVersion?.days.orEmpty(),
                // Without suggestions nothing starts heavier, so the stagnation is shown.
                options =
                    if (state.suggestsWeights) state.progressionOptions
                    else ProgressionOptions(startsAtBestSet = false),
            )
        }
    val variantsWithHistory =
        remember(snapshot.sessions, snapshot.variants) {
            val usedIds =
                snapshot.sessions.flatMap { s -> s.exercises.map { it.variantId } }.toSet()
            snapshot.variants.filter { usedIds.contains(it.id) }
        }
    val activeVariant =
        remember(selectedVariantId, snapshot) {
            variantsWithHistory.firstOrNull { it.id == selectedVariantId }
                ?: snapshot.lastTrainedVariantId()?.let { id ->
                    variantsWithHistory.first { it.id == id }
                }
        }
    val progressPoints =
        remember(activeVariant?.id, snapshot.sessions) {
            activeVariant?.let { StatisticsEngine.progress(it.id, snapshot.sessions) }.orEmpty()
        }
    val records =
        remember(activeVariant?.id, snapshot.sessions) {
            activeVariant?.let { StatisticsEngine.records(it.id, snapshot.sessions) }
        }

    fun variantDisplayName(variant: Variant): String {
        val exName =
            snapshot.exercises.firstOrNull { it.id == variant.exerciseId }?.name
                ?: resources.getString(R.string.stats_exercise_fallback)
        return "$exName · ${AppFormatting.variantName(variant, isGerman)}"
    }

    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 120.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        if (tracksBodyWeight) {
            item { BodyWeightCard(store) }
        }

        // Frequency card (12 weeks)
        item {
            GymSectionCard {
                Text(
                    text = stringResource(R.string.stats_frequency_title),
                    style =
                        MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold),
                )
                Spacer(Modifier.height(10.dp))
                FlowRow(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                    itemVerticalAlignment = Alignment.Bottom,
                ) {
                    Column(modifier = Modifier.padding(end = 16.dp)) {
                        Text(
                            text = AppFormatting.formatNumber(frequencySummary.sessionsPerWeek),
                            style =
                                MaterialTheme.typography.headlineMedium.copy(
                                    fontWeight = FontWeight.Bold
                                ),
                            color = MaterialTheme.colorScheme.primary,
                        )
                        Text(
                            text = stringResource(R.string.stats_sessions_per_week),
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                    Column {
                        Text(
                            text = "${frequencySummary.totalSessionsInWindow}",
                            style =
                                MaterialTheme.typography.titleLarge.copy(
                                    fontWeight = FontWeight.Bold
                                ),
                        )
                        Text(
                            text = stringResource(R.string.stats_total_sessions),
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
                if (frequencySummary.daysSinceTrainingDay.isNotEmpty()) {
                    GymSectionDivider()
                    frequencySummary.daysSinceTrainingDay.forEachIndexed { idx, recency ->
                        val recencyText =
                            recency.daysSinceLastSession?.let {
                                stringResource(R.string.stats_days_ago, it)
                            } ?: stringResource(R.string.stats_not_yet)
                        Row(
                            modifier =
                                Modifier.fillMaxWidth()
                                    .padding(vertical = if (idx == 0) 2.dp else 4.dp),
                            horizontalArrangement = Arrangement.SpaceBetween,
                        ) {
                            Text(
                                text = recency.dayName,
                                style = MaterialTheme.typography.bodyMedium,
                                modifier = Modifier.weight(1f),
                            )
                            Spacer(Modifier.width(8.dp))
                            Text(
                                text = recencyText,
                                style = MaterialTheme.typography.bodyMedium,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                    }
                }
            }
        }

        // Weekly muscle volume card with Alpha-Blue horizontal bars
        item {
            GymSectionCard {
                Text(
                    text = stringResource(R.string.stats_muscle_volume_title),
                    style =
                        MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold),
                )
                Spacer(Modifier.height(10.dp))
                GymSegmentedSelector(
                    options = StatisticsPeriod.entries,
                    selected = period,
                    labelFor = { option ->
                        when (option) {
                            StatisticsPeriod.week -> resources.getString(R.string.stats_period_week)
                            StatisticsPeriod.fourWeeks ->
                                resources.getString(R.string.stats_period_4_weeks)
                            StatisticsPeriod.twelveWeeks ->
                                resources.getString(R.string.stats_period_12_weeks)
                        }
                    },
                    onSelect = { period = it },
                )
                Spacer(Modifier.height(12.dp))
                if (muscleVolumes.isEmpty()) {
                    Text(
                        text = stringResource(R.string.stats_no_working_sets),
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                } else {
                    val maxSets = max(1.0, muscleVolumes.maxOf { it.workingSets })
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        muscleVolumes.forEach { entry ->
                            val fraction = (entry.workingSets / maxSets).toFloat().coerceIn(0f, 1f)
                            Column(modifier = Modifier.fillMaxWidth()) {
                                // The numbers move below the muscle when both do not fit.
                                FlowRow(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    itemVerticalAlignment = Alignment.CenterVertically,
                                ) {
                                    Text(
                                        text =
                                            AppFormatting.localizedMuscle(entry.muscle, isGerman),
                                        style =
                                            MaterialTheme.typography.bodyMedium.copy(
                                                fontWeight = FontWeight.Medium
                                            ),
                                        modifier = Modifier.padding(end = 8.dp),
                                    )
                                    Text(
                                        text =
                                            "${setCountText(entry.workingSets)} · ${
                                            AppFormatting.formatVolume(entry.tonnage, state.weightUnit)
                                        }",
                                        style = MaterialTheme.typography.labelMedium,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    )
                                }
                                Spacer(Modifier.height(4.dp))
                                Box(
                                    modifier =
                                        Modifier.fillMaxWidth()
                                            .height(8.dp)
                                            .clip(RoundedCornerShape(999.dp))
                                            .background(MaterialTheme.colorScheme.surfaceVariant)
                                ) {
                                    Box(
                                        modifier =
                                            Modifier.fillMaxWidth(fraction)
                                                .fillMaxHeight()
                                                .clip(RoundedCornerShape(999.dp))
                                                .background(MaterialTheme.colorScheme.primary)
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }

        // Progress chart / table card
        item {
            GymSectionCard {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = stringResource(R.string.stats_progress_title),
                        style =
                            MaterialTheme.typography.titleMedium.copy(
                                fontWeight = FontWeight.SemiBold
                            ),
                    )
                    GymFilterChip(
                        selected = showDataTable,
                        onClick = { showDataTable = !showDataTable },
                        label = { Text(stringResource(R.string.stats_table_toggle)) },
                    )
                }

                if (activeVariant != null) {
                    Spacer(Modifier.height(8.dp))
                    GymOutlinedButton(
                        onClick = { showVariantPicker = true },
                        modifier = Modifier.fillMaxWidth(),
                        // Less than the default, so that long exercise names fit with large fonts.
                        contentPadding = PaddingValues(horizontal = 12.dp, vertical = 8.dp),
                    ) {
                        Text(
                            text = variantDisplayName(activeVariant),
                            modifier = Modifier.weight(1f),
                        )
                        Icon(Icons.Filled.ArrowDropDown, contentDescription = null)
                    }

                    Spacer(Modifier.height(10.dp))
                    GymSegmentedSelector(
                        options = ProgressMetric.entries,
                        selected = metric,
                        labelFor = { m ->
                            when (m) {
                                ProgressMetric.ESTIMATED_1RM ->
                                    resources.getString(R.string.stats_metric_1rm)
                                ProgressMetric.TOP_SET_WEIGHT ->
                                    resources.getString(R.string.stats_metric_top_set)
                            }
                        },
                        onSelect = {
                            metric = it
                            selectedPointIndex = null
                        },
                    )

                    Spacer(Modifier.height(12.dp))
                    if (progressPoints.isEmpty()) {
                        Text(
                            text = stringResource(R.string.stats_no_working_sets),
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    } else if (showDataTable) {
                        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            progressPoints.reversed().forEach { point ->
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                ) {
                                    Text(
                                        text = shortDateFormatter.format(point.date),
                                        style = MaterialTheme.typography.bodySmall,
                                    )
                                    Text(
                                        text =
                                            "${AppFormatting.formatWeightNumber(point.topSetWeight, state.weightUnit)} × ${point.topSetReps} · 1RM ${
                                            AppFormatting.formatWeightNumber(point.estimated1RM, state.weightUnit)
                                        }",
                                        style = MaterialTheme.typography.bodySmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    )
                                }
                            }
                        }
                    } else {
                        val use1RM = metric == ProgressMetric.ESTIMATED_1RM
                        val chartDesc =
                            stringResource(
                                R.string.stats_chart_a11y,
                                variantDisplayName(activeVariant),
                                progressPoints.size,
                            )
                        ProgressLineChart(
                            points = progressPoints,
                            use1RM = use1RM,
                            unit = state.weightUnit,
                            selectedIndex = selectedPointIndex,
                            onSelectIndex = { selectedPointIndex = it },
                            modifier =
                                Modifier.fillMaxWidth().semantics {
                                    contentDescription = chartDesc
                                },
                        )

                        val highlightIndex =
                            selectedPointIndex?.takeIf { it in progressPoints.indices }
                                ?: progressPoints.lastIndex
                        val pt = progressPoints[highlightIndex]
                        Spacer(Modifier.height(8.dp))
                        Text(
                            text =
                                "${shortDateFormatter.format(pt.date)}: ${AppFormatting.formatWeightNumber(pt.topSetWeight, state.weightUnit)} × ${pt.topSetReps} (1RM ${
                                AppFormatting.formatWeightNumber(pt.estimated1RM, state.weightUnit)
                            } ${state.weightUnit.rawValue})",
                            style =
                                MaterialTheme.typography.bodySmall.copy(
                                    fontWeight = FontWeight.Medium
                                ),
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
            }
        }

        // Personal records card
        item {
            GymSectionCard {
                Text(
                    text = stringResource(R.string.stats_records_title),
                    style =
                        MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold),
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

        // Stagnation alerts card (only shown when stagnating variants exist)
        if (stagnating.isNotEmpty()) {
            item {
                GymSectionCard {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(
                            imageVector = Icons.Filled.Warning,
                            contentDescription = null,
                            tint = warningFg,
                            modifier = Modifier.size(20.dp),
                        )
                        Spacer(Modifier.width(8.dp))
                        Text(
                            text = stringResource(R.string.stats_stagnation_title),
                            style =
                                MaterialTheme.typography.titleMedium.copy(
                                    fontWeight = FontWeight.SemiBold
                                ),
                            color = warningFg,
                        )
                    }
                    Spacer(Modifier.height(6.dp))
                    if (
                        state.suggestsWeights &&
                            stagnating.any { it.resetWeight != null || it.resetReps != null }
                    ) {
                        Text(
                            text = stringResource(R.string.stats_stagnation_hint),
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                    Spacer(Modifier.height(10.dp))
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        stagnating.forEach { item ->
                            val variant = snapshot.variants.firstOrNull { it.id == item.variantId }
                            val label =
                                variant?.let(::variantDisplayName)
                                    ?: stringResource(R.string.stats_variant_fallback)
                            val formattedLoad =
                                AppFormatting.formatWeight(
                                    value = item.workingWeight,
                                    kind = variant?.weightKind ?: WeightKind.absolute,
                                    unit = item.weightUnit,
                                )
                            Surface(
                                color = warningBg,
                                shape = RoundedCornerShape(12.dp),
                                modifier = Modifier.fillMaxWidth(),
                            ) {
                                Row(
                                    modifier =
                                        Modifier.fillMaxWidth()
                                            .padding(horizontal = 12.dp, vertical = 10.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                ) {
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text(
                                            text = label,
                                            style =
                                                MaterialTheme.typography.bodyMedium.copy(
                                                    fontWeight = FontWeight.SemiBold
                                                ),
                                            color = warningFg,
                                        )
                                        item.trainingDayId?.let(snapshot::trainingDayName)?.let {
                                            Text(
                                                text = it,
                                                style = MaterialTheme.typography.bodySmall,
                                                color = warningFg,
                                            )
                                        }
                                        Text(
                                            text =
                                                stringResource(
                                                    R.string.stats_flat_sessions,
                                                    item.sessionsWithoutProgress,
                                                    formattedLoad,
                                                ),
                                            style = MaterialTheme.typography.bodySmall,
                                            color = warningFg,
                                        )
                                        item.resetReps
                                            ?.takeIf { state.suggestsWeights }
                                            ?.let { reps ->
                                                Text(
                                                    text =
                                                        stringResource(
                                                            R.string.stats_suggested_reps,
                                                            reps.joinToString(", "),
                                                        ),
                                                    style = MaterialTheme.typography.bodySmall,
                                                    color = warningFg,
                                                )
                                            }
                                        item.resetWeight
                                            ?.takeIf { state.suggestsWeights }
                                            ?.let { resetWeight ->
                                                val suggestedLoad =
                                                    AppFormatting.formatWeight(
                                                        value = resetWeight,
                                                        kind =
                                                            variant?.weightKind
                                                                ?: WeightKind.absolute,
                                                        unit = item.weightUnit,
                                                    )
                                                Text(
                                                    text =
                                                        stringResource(
                                                            R.string.stats_suggested_weight,
                                                            suggestedLoad,
                                                        ),
                                                    style = MaterialTheme.typography.bodySmall,
                                                    color = warningFg,
                                                )
                                            }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    if (showVariantPicker) {
        VariantPickerSheet(
            title = stringResource(R.string.stats_choose_variant),
            options = snapshot.variantOptions(variantsWithHistory, isGerman),
            selectedId = activeVariant?.id,
            onPick = {
                selectedVariantId = it
                selectedPointIndex = null
                showVariantPicker = false
            },
            onDismiss = { showVariantPicker = false },
        )
    }
}

@Composable
private fun setCountText(sets: Double): String {
    val shown = AppFormatting.roundSetCount(sets)
    return if (shown == 1.0) {
        stringResource(R.string.stats_one_set)
    } else {
        stringResource(R.string.stats_sets_format, AppFormatting.formatNumber(shown))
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
    use1RM: Boolean,
    unit: WeightUnit,
    selectedIndex: Int?,
    onSelectIndex: (Int) -> Unit,
    modifier: Modifier = Modifier,
) {
    val values = points.map { if (use1RM) it.estimated1RM else it.topSetWeight }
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
                text = "${AppFormatting.formatWeight(rawMax, unit = unit)}",
                style = MaterialTheme.typography.labelSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Text(
                text = "${AppFormatting.formatWeight(rawMin, unit = unit)}",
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
