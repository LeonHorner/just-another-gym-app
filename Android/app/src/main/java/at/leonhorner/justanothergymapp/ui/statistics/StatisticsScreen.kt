package at.leonhorner.justanothergymapp.ui.statistics

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ShowChart
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.statistics.ExerciseOverview
import at.leonhorner.justanothergymapp.core.statistics.FrequencySummary
import at.leonhorner.justanothergymapp.core.statistics.StatisticsEngine
import at.leonhorner.justanothergymapp.core.statistics.StatisticsPeriod
import at.leonhorner.justanothergymapp.core.statistics.VariantTrend
import at.leonhorner.justanothergymapp.core.statistics.exerciseOverview
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.GymStoreState
import at.leonhorner.justanothergymapp.ui.bodyweight.BodyWeightCard
import at.leonhorner.justanothergymapp.ui.bodyweight.LocalTracksBodyWeight
import at.leonhorner.justanothergymapp.ui.components.GymEmptyStateCard
import at.leonhorner.justanothergymapp.ui.components.GymFilterChip
import at.leonhorner.justanothergymapp.ui.components.GymListRow
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymSectionDivider
import java.time.Instant
import java.time.ZoneId
import java.util.UUID

/** Pages that open from the statistics tab. */
sealed interface StatisticsPage {
    data class VariantDetails(val variantId: UUID) : StatisticsPage

    data object AllExercises : StatisticsPage

    data class Muscles(val period: StatisticsPeriod) : StatisticsPage

    data object Stagnation : StatisticsPage
}

/**
 * Statistics tab: what needs attention, then pinned exercises, those of the active plan and the
 * overall numbers.
 */
@Composable
fun StatisticsScreen(
    store: GymStore,
    darkTheme: Boolean = isSystemInDarkTheme(),
) {
    val state by store.state.collectAsState()
    var period by remember { mutableStateOf(StatisticsPeriod.fourWeeks) }
    // Every open page lies above the one that opened it.
    val pages = remember { mutableStateListOf<StatisticsPage>() }

    if (state.snapshot.sessions.isEmpty()) {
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

    Overview(store, state, darkTheme, period, { period = it }, onOpen = { pages.add(it) })

    pages.forEachIndexed { index, page ->
        key(index) {
            val onDismiss = { pages.removeRange(index, pages.size) }
            when (page) {
                is StatisticsPage.VariantDetails ->
                    VariantStatisticsSheet(store, page.variantId, darkTheme, onDismiss)
                StatisticsPage.AllExercises ->
                    StatisticsExercisesSheet(store, darkTheme, { pages.add(it) }, onDismiss)
                is StatisticsPage.Muscles -> MuscleVolumeSheet(store, page.period, onDismiss)
                StatisticsPage.Stagnation -> StagnationSheet(store, { pages.add(it) }, onDismiss)
            }
        }
    }
}

@Composable
private fun Overview(
    store: GymStore,
    state: GymStoreState,
    darkTheme: Boolean,
    period: StatisticsPeriod,
    onPeriodChange: (StatisticsPeriod) -> Unit,
    onOpen: (StatisticsPage) -> Unit,
) {
    val tracksBodyWeight = LocalTracksBodyWeight.current
    var selectedDayId by remember { mutableStateOf<UUID?>(null) }
    val now = store.now()
    val stagnating = remember(state) { state.stagnatingVariants() }
    val overview = remember(state, now) { state.exerciseOverview(stagnating, now) }
    val frequency =
        remember(state, now) {
            StatisticsEngine.frequency(
                sessions = state.snapshot.sessions,
                activePlanVersion = state.activePlan?.latestVersion,
                now = now,
                zoneId = ZoneId.systemDefault(),
                period = StatisticsPeriod.twelveWeeks,
            )
        }
    val stagnatingIds = stagnating.map { it.variantId }.toSet()
    val note = stringResource(R.string.stats_trend_note)

    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 120.dp),
        verticalArrangement = Arrangement.spacedBy(20.dp),
    ) {
        // Without keys, the top stays visible when the first exercise is pinned.
        if (stagnating.isNotEmpty()) {
            item { StagnationCard(state, stagnating, darkTheme, onOpen) }
        }
        // The first list explains the numbers of all of them.
        if (overview.pinned.isNotEmpty()) {
            item {
                StatisticsSection(stringResource(R.string.stats_pinned_title), note) {
                    TrendCard(state, overview.pinned, stagnatingIds, darkTheme, null, onOpen)
                }
            }
        }
        if (overview.days.isNotEmpty()) {
            item {
                StatisticsSection(
                    stringResource(R.string.stats_plan_exercises_title),
                    note.takeIf { overview.pinned.isEmpty() },
                ) {
                    PlanExercises(
                        state = state,
                        overview = overview,
                        darkTheme = darkTheme,
                        selectedDayId = selectedDayId,
                        onSelectDay = { selectedDayId = it },
                        onOpen = onOpen,
                    )
                }
            }
        }
        if (overview.recent.isNotEmpty()) {
            item {
                StatisticsSection(
                    stringResource(R.string.stats_recent_title),
                    note.takeIf { overview.pinned.isEmpty() && overview.days.isEmpty() },
                ) {
                    TrendCard(state, overview.recent, stagnatingIds, darkTheme, now, onOpen)
                }
            }
        }
        item {
            GymSectionCard(contentPadding = PaddingValues(0.dp)) {
                GymListRow(
                    title = stringResource(R.string.stats_all_exercises),
                    subtitle = stringResource(R.string.stats_all_exercises_hint),
                    titleColor = MaterialTheme.colorScheme.primary,
                    onClick = { onOpen(StatisticsPage.AllExercises) },
                )
            }
        }
        item {
            StatisticsSection(stringResource(R.string.stats_muscles_title)) {
                MuscleVolumeCard(
                    store = store,
                    period = period,
                    onPeriodChange = onPeriodChange,
                    limit = 5,
                    onShowAll = { onOpen(StatisticsPage.Muscles(period)) },
                )
            }
        }
        item {
            StatisticsSection(stringResource(R.string.stats_frequency_title)) {
                FrequencyCard(frequency)
            }
        }
        if (tracksBodyWeight) {
            item { BodyWeightCard(store) }
        }
    }
}

/** Heading with content below it. [note] explains the numbers of the section. */
@Composable
private fun StatisticsSection(
    title: String,
    note: String? = null,
    content: @Composable () -> Unit,
) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        // The note moves below the title when both do not fit side by side.
        FlowRow(
            modifier = Modifier.fillMaxWidth().padding(horizontal = 4.dp),
            horizontalArrangement = Arrangement.SpaceBetween,
            itemVerticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                title,
                style = MaterialTheme.typography.titleMedium,
                modifier = Modifier.padding(end = 12.dp).semantics { heading() },
            )
            if (note != null) {
                Text(
                    note,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
        content()
    }
}

@Composable
private fun PlanExercises(
    state: GymStoreState,
    overview: ExerciseOverview,
    darkTheme: Boolean,
    selectedDayId: UUID?,
    onSelectDay: (UUID) -> Unit,
    onOpen: (StatisticsPage) -> Unit,
) {
    val day =
        overview.days.firstOrNull { it.dayId == selectedDayId }
            ?: overview.days.first { it.dayId == overview.initialDayId }
    if (overview.days.size > 1) {
        Row(
            modifier = Modifier.horizontalScroll(rememberScrollState()),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            overview.days.forEach { option ->
                GymFilterChip(
                    selected = option.dayId == day.dayId,
                    onClick = { onSelectDay(option.dayId) },
                    label = { Text(option.dayName) },
                )
            }
        }
    }
    GymSectionCard(contentPadding = PaddingValues(0.dp)) {
        day.exercises.forEachIndexed { index, planned ->
            if (index > 0) GymSectionDivider(inset = 16.dp, verticalPadding = 0.dp)
            val trend = planned.trend
            if (trend == null) {
                GymListRow(
                    title = state.snapshot.exerciseName(planned.exerciseId),
                    subtitle = stringResource(R.string.stats_not_trained),
                )
            } else {
                ExerciseTrendRow(
                    state = state,
                    trend = trend,
                    isStagnating = planned.isStagnating,
                    darkTheme = darkTheme,
                    onClick = { onOpen(StatisticsPage.VariantDetails(trend.variantId)) },
                )
            }
        }
    }
}

/** With [now], the rows say when the exercise was trained instead of its top set. */
@Composable
private fun TrendCard(
    state: GymStoreState,
    trends: List<VariantTrend>,
    stagnatingIds: Set<UUID>,
    darkTheme: Boolean,
    now: Instant?,
    onOpen: (StatisticsPage) -> Unit,
) {
    GymSectionCard(contentPadding = PaddingValues(0.dp)) {
        trends.forEachIndexed { index, trend ->
            if (index > 0) GymSectionDivider(inset = 16.dp, verticalPadding = 0.dp)
            ExerciseTrendRow(
                state = state,
                trend = trend,
                isStagnating = trend.variantId in stagnatingIds,
                darkTheme = darkTheme,
                now = now,
                onClick = { onOpen(StatisticsPage.VariantDetails(trend.variantId)) },
            )
        }
    }
}

@Composable
private fun FrequencyCard(summary: FrequencySummary) {
    GymSectionCard {
        FlowRow(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalArrangement = Arrangement.spacedBy(8.dp),
            itemVerticalAlignment = Alignment.Bottom,
        ) {
            Column(modifier = Modifier.padding(end = 16.dp)) {
                Text(
                    text = AppFormatting.formatNumber(summary.sessionsPerWeek),
                    style =
                        MaterialTheme.typography.headlineMedium.copy(fontWeight = FontWeight.Bold),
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
                    text = "${summary.totalSessionsInWindow}",
                    style = MaterialTheme.typography.titleLarge.copy(fontWeight = FontWeight.Bold),
                )
                Text(
                    text = stringResource(R.string.stats_total_sessions),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
        if (summary.daysSinceTrainingDay.isNotEmpty()) {
            GymSectionDivider()
            summary.daysSinceTrainingDay.forEachIndexed { idx, recency ->
                val recencyText =
                    recency.daysSinceLastSession?.let {
                        stringResource(R.string.stats_days_ago, it)
                    } ?: stringResource(R.string.stats_not_yet)
                Row(
                    modifier =
                        Modifier.fillMaxWidth().padding(vertical = if (idx == 0) 2.dp else 4.dp),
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
