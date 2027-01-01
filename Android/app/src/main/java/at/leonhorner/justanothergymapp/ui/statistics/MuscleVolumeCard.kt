package at.leonhorner.justanothergymapp.ui.statistics

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.statistics.StatisticsEngine
import at.leonhorner.justanothergymapp.core.statistics.StatisticsPeriod
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.ui.components.GymChevron
import at.leonhorner.justanothergymapp.ui.components.GymFullScreenSheet
import at.leonhorner.justanothergymapp.ui.components.GymListRow
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymSectionDivider
import at.leonhorner.justanothergymapp.ui.components.GymSegmentedSelector
import java.time.ZoneId
import kotlin.math.max

/**
 * Working sets per muscle group and week. With a [limit], only the muscles with the most sets are
 * shown and a row opens the page with all of them and their tonnage.
 */
@Composable
fun MuscleVolumeCard(
    store: GymStore,
    period: StatisticsPeriod,
    onPeriodChange: (StatisticsPeriod) -> Unit,
    limit: Int? = null,
    onShowAll: () -> Unit = {},
) {
    val state by store.state.collectAsState()
    val resources = LocalResources.current
    val isGerman = AppFormatting.isGermanLocale()
    val snapshot = state.snapshot
    val now = store.now()
    val muscleVolumes =
        remember(snapshot, period, now) {
            StatisticsEngine.muscleVolume(
                sessions = snapshot.sessions,
                variants = snapshot.variants,
                exercises = snapshot.exercises,
                period = period,
                now = now,
                zoneId = ZoneId.systemDefault(),
            )
        }
    GymSectionCard(contentPadding = PaddingValues(0.dp)) {
        Column(modifier = Modifier.padding(16.dp)) {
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
                onSelect = onPeriodChange,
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
                    muscleVolumes.take(limit ?: muscleVolumes.size).forEach { entry ->
                        val fraction = (entry.workingSets / maxSets).toFloat().coerceIn(0f, 1f)
                        Column(modifier = Modifier.fillMaxWidth()) {
                            // The numbers move below the muscle when both do not fit.
                            FlowRow(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                itemVerticalAlignment = Alignment.CenterVertically,
                            ) {
                                Text(
                                    text = AppFormatting.localizedMuscle(entry.muscle, isGerman),
                                    style =
                                        MaterialTheme.typography.bodyMedium.copy(
                                            fontWeight = FontWeight.Medium
                                        ),
                                    modifier = Modifier.padding(end = 8.dp),
                                )
                                Text(
                                    text =
                                        if (limit != null) {
                                            setCountText(entry.workingSets)
                                        } else {
                                            "${setCountText(entry.workingSets)} · ${
                                                    AppFormatting.formatVolume(entry.tonnage, state.weightUnit)
                                                }"
                                        },
                                    style = MaterialTheme.typography.labelMedium,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            }
                            Spacer(Modifier.height(4.dp))
                            MuscleVolumeBar(fraction)
                        }
                    }
                }
            }
        }
        if (limit != null && muscleVolumes.isNotEmpty()) {
            GymSectionDivider(verticalPadding = 0.dp)
            GymListRow(
                title = stringResource(R.string.stats_all_muscles),
                titleColor = MaterialTheme.colorScheme.primary,
                onClick = onShowAll,
                trailing = {
                    Text(
                        "${muscleVolumes.size}",
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    GymChevron()
                },
            )
        }
    }
}

/** All trained muscle groups with sets and tonnage per week. */
@Composable
fun MuscleVolumeSheet(store: GymStore, initialPeriod: StatisticsPeriod, onDismiss: () -> Unit) {
    var period by remember { mutableStateOf(initialPeriod) }
    GymFullScreenSheet(
        title = stringResource(R.string.stats_muscles_title),
        onDismiss = onDismiss,
    ) { innerPadding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize().padding(innerPadding),
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 24.dp),
        ) {
            item { MuscleVolumeCard(store, period, { period = it }) }
        }
    }
}

/** The sets of a muscle group in relation to the group with the most. The numbers say the same. */
@Composable
fun MuscleVolumeBar(fraction: Float, color: Color = MaterialTheme.colorScheme.primary) {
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
                    .background(color)
        )
    }
}

/** Sets with one decimal, because secondary muscles count half. */
@Composable
fun setCountText(sets: Double): String {
    val shown = AppFormatting.roundSetCount(sets)
    return if (shown == 1.0) {
        stringResource(R.string.stats_one_set)
    } else {
        stringResource(R.string.stats_sets_format, AppFormatting.formatNumber(shown))
    }
}
