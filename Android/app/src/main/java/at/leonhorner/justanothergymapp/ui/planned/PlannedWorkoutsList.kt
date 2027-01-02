package at.leonhorner.justanothergymapp.ui.planned

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CalendarMonth
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.outlined.PlayCircle
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.PlanDayState
import at.leonhorner.justanothergymapp.core.model.PlannedWorkout
import at.leonhorner.justanothergymapp.core.model.completed
import at.leonhorner.justanothergymapp.core.model.dated
import at.leonhorner.justanothergymapp.core.model.undated
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.ui.components.GymEmptyStateCard
import at.leonhorner.justanothergymapp.ui.components.GymListRow
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.components.GymSectionDivider
import at.leonhorner.justanothergymapp.ui.components.PlanDayStateLabel
import at.leonhorner.justanothergymapp.ui.theme.GymThemeTokens
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

/** All planned single workouts: with a date, without one, and done ones to plan them again. */
@Composable
fun PlannedWorkoutsList(store: GymStore, pages: PlannedWorkoutPagesState) {
    val state by store.state.collectAsState()
    val workouts = state.snapshot.plannedWorkouts
    if (workouts.isEmpty()) {
        GymEmptyStateCard(
            icon = Icons.Filled.CalendarMonth,
            title = stringResource(R.string.planned_empty_title),
            subtitle = stringResource(R.string.planned_empty_subtitle),
            actionLabel = stringResource(R.string.planned_new),
            onAction = { pages.plan(store.now()) },
            modifier = Modifier.fillMaxSize(),
        )
        return
    }
    val today = store.now().atZone(ZoneId.systemDefault()).toLocalDate()
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 24.dp),
        verticalArrangement = Arrangement.spacedBy(20.dp),
    ) {
        section(R.string.planned_dated, workouts.dated) {
            PlannedWorkoutRow(it, today, onOpen = { pages.openedId = it.id })
        }
        section(R.string.planned_undated, workouts.undated) {
            PlannedWorkoutRow(it, today, onOpen = { pages.openedId = it.id })
        }
        section(R.string.planned_completed, workouts.completed) {
            CompletedRow(
                it,
                onOpen = { pages.openedId = it.id },
                onPlanAgain = { pages.planAgain(it, store.now()) },
            )
        }
    }
}

private fun LazyListScope.section(
    titleId: Int,
    workouts: List<PlannedWorkout>,
    row: @Composable (PlannedWorkout) -> Unit,
) {
    if (workouts.isEmpty()) return
    item(key = titleId) {
        GymSectionCard(header = stringResource(titleId), contentPadding = PaddingValues(0.dp)) {
            workouts.forEachIndexed { index, workout ->
                if (index > 0) GymSectionDivider(inset = 16.dp, verticalPadding = 0.dp)
                row(workout)
            }
        }
    }
}

@Composable
private fun CompletedRow(workout: PlannedWorkout, onOpen: () -> Unit, onPlanAgain: () -> Unit) {
    val againLabel = "${stringResource(R.string.planned_again)}, ${workout.name}"
    GymListRow(title = workout.name, onClick = onOpen)
    Row(
        modifier = Modifier.padding(start = 16.dp, end = 4.dp, bottom = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        PlannedWorkoutCompletedLabel(workout, Modifier.weight(1f))
        TextButton(
            onClick = onPlanAgain,
            modifier = Modifier.semantics { contentDescription = againLabel },
        ) {
            Text(stringResource(R.string.planned_again))
        }
    }
}

/**
 * Name and summary of a planned single workout, which opens its page, with a button that starts it
 * right away.
 */
@Composable
internal fun PlannedWorkoutRow(
    workout: PlannedWorkout,
    today: LocalDate,
    onOpen: () -> Unit,
    /** Not needed below the date itself. */
    showsDay: Boolean = true,
) {
    val start = LocalStartPlannedWorkout.current
    Row(verticalAlignment = Alignment.CenterVertically) {
        GymListRow(
            title = workout.name,
            subtitle = plannedWorkoutSummary(workout, today, showsDay),
            onClick = onOpen,
            leading =
                if (showsDay && workout.day != null) {
                    {
                        Icon(
                            Icons.Filled.CalendarMonth,
                            contentDescription = null,
                            tint = MaterialTheme.colorScheme.primary,
                        )
                    }
                } else {
                    null
                },
            trailing = {},
            modifier = Modifier.weight(1f),
        )
        if (LocalRunningPlannedWorkoutId.current == workout.id) {
            Row(Modifier.padding(end = 16.dp)) { PlanDayStateLabel(PlanDayState.RUNNING) }
        } else {
            IconButton(
                onClick = { start(workout) },
                modifier = Modifier.padding(end = 8.dp).size(48.dp),
            ) {
                Icon(
                    Icons.Outlined.PlayCircle,
                    contentDescription = stringResource(R.string.home_start_day, workout.name),
                    tint = MaterialTheme.colorScheme.primary,
                    modifier = Modifier.size(30.dp),
                )
            }
        }
    }
}

/** Green check and the day the workout was done. */
@Composable
internal fun PlannedWorkoutCompletedLabel(workout: PlannedWorkout, modifier: Modifier = Modifier) {
    val completedAt = workout.completedAt ?: return
    val formatter =
        DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withZone(ZoneId.systemDefault())
    val darkTheme = MaterialTheme.colorScheme.background.luminance() < 0.5f
    Row(
        modifier = modifier,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(
            Icons.Filled.CheckCircle,
            contentDescription = null,
            tint =
                if (darkTheme) GymThemeTokens.CompletedTextDark
                else GymThemeTokens.CompletedTextLight,
            modifier = Modifier.size(18.dp),
        )
        Text(
            text = stringResource(R.string.planned_completed_on, formatter.format(completedAt)),
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
    }
}
