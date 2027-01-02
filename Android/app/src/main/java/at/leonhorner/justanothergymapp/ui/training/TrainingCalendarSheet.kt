package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.BodyWeightEntry
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.PlannedWorkout
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.training.CalendarDayCell
import at.leonhorner.justanothergymapp.training.CalendarRow
import at.leonhorner.justanothergymapp.training.TrainingCalendarModel
import at.leonhorner.justanothergymapp.ui.bodyweight.BodyWeightEditorSheet
import at.leonhorner.justanothergymapp.ui.bodyweight.LocalTracksBodyWeight
import at.leonhorner.justanothergymapp.ui.components.GymChevron
import at.leonhorner.justanothergymapp.ui.components.GymFullScreenSheet
import at.leonhorner.justanothergymapp.ui.planned.PlannedWorkoutRow
import at.leonhorner.justanothergymapp.ui.theme.GymThemeTokens
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale
import kotlinx.coroutines.flow.collectIndexed
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.filter
import kotlinx.coroutines.launch

/**
 * Vertically scrolling calendar that opens with today selected. Tapping a day shows its workouts
 * below, tapping it again hides them.
 */
@Composable
fun TrainingCalendarSheet(
    store: GymStore,
    onSelectSession: (WorkoutSession) -> Unit,
    onDismiss: () -> Unit,
    onSelectPlannedWorkout: (PlannedWorkout) -> Unit = {},
    /** Plans a new workout on the day. */
    onPlanWorkout: (LocalDate) -> Unit = {},
) {
    val state by store.state.collectAsState()
    val today = remember { store.now().atZone(ZoneId.systemDefault()).toLocalDate() }
    var selectedDate by remember { mutableStateOf<LocalDate?>(today) }

    val tracksBodyWeight = LocalTracksBodyWeight.current
    val bodyWeights = if (tracksBodyWeight) state.snapshot.bodyWeights else emptyList()
    var editedWeight by remember { mutableStateOf<BodyWeightEntry?>(null) }
    var isAddingWeight by remember { mutableStateOf(false) }

    val plannedWorkouts =
        remember(state.snapshot.plannedWorkouts) {
            TrainingCalendarModel.plannedWorkoutsByDay(state.snapshot.plannedWorkouts)
        }

    val rows =
        remember(state.snapshot.sessions, bodyWeights, plannedWorkouts) {
            val months =
                TrainingCalendarModel.months(
                    store.now(),
                    state.snapshot.sessions,
                    bodyWeights = bodyWeights,
                    plannedDays = plannedWorkouts.keys,
                )
            TrainingCalendarModel.rows(
                months,
                store.now(),
                state.snapshot.sessions,
                bodyWeights = bodyWeights,
                plannedWorkouts = plannedWorkouts,
            )
        }
    fun rowOf(date: LocalDate) = rows.indexOfFirst { it is CalendarRow.Week && it.contains(date) }

    val listState =
        rememberLazyListState(initialFirstVisibleItemIndex = rowOf(today).coerceAtLeast(0))
    val scope = rememberCoroutineScope()
    val weekdayLabels = remember { TrainingCalendarModel.weekdayLabels() }

    LaunchedEffect(listState) {
        val heights = snapshotFlow {
            listState.layoutInfo.viewportSize.height
        }
            .filter { it > 0 }
            .distinctUntilChanged()
        heights.collectIndexed { index, _ ->
            if (index == 0) {
                listState.scrollToItem(rowOf(today), listState.centeringOffset(rowOf(today)))
            } else {
                // The workouts of the selected day take space from the calendar and must not cover
                // the day.
                selectedDate?.let { listState.reveal(rowOf(it)) }
            }
        }
    }

    GymFullScreenSheet(
        title = stringResource(R.string.calendar_title),
        onDismiss = onDismiss,
        actions = {
            TextButton(
                onClick = {
                    selectedDate = today
                    scope.launch {
                        // Selecting today can change the height of the calendar.
                        withFrameNanos {}
                        listState.animateScrollToItem(
                            rowOf(today),
                            listState.centeringOffset(rowOf(today)),
                        )
                    }
                }
            ) {
                Text(stringResource(R.string.calendar_today))
            }
        },
    ) { innerPadding ->
        BoxWithConstraints(
            modifier = Modifier.fillMaxSize().padding(top = innerPadding.calculateTopPadding())
        ) {
            val maxDetailHeight = maxHeight / 2
            Column(modifier = Modifier.fillMaxSize()) {
                if (tracksBodyWeight || plannedWorkouts.isNotEmpty()) {
                    Legend(
                        hasPlannedWorkouts = plannedWorkouts.isNotEmpty(),
                        hasBodyWeights = tracksBodyWeight,
                    )
                }
                WeekdayRow(weekdayLabels)
                HorizontalDivider()
                LazyColumn(
                    state = listState,
                    modifier = Modifier.fillMaxWidth().weight(1f).testTag(CALENDAR_LIST_TAG),
                    contentPadding =
                        PaddingValues(
                            start = 16.dp,
                            end = 16.dp,
                            // The calendar reaches the edge of the screen while no day is selected.
                            bottom =
                                12.dp +
                                    if (selectedDate == null) innerPadding.calculateBottomPadding()
                                    else 0.dp,
                        ),
                ) {
                    items(rows, key = { it.key }, contentType = { it::class }) { row ->
                        when (row) {
                            is CalendarRow.Title -> MonthTitle(row)
                            is CalendarRow.Week ->
                                WeekRow(row, selectedDate) { date ->
                                    selectedDate = date.takeIf { it != selectedDate }
                                }
                        }
                    }
                }
                selectedDate?.let { date ->
                    HorizontalDivider()
                    SelectedDay(
                        date = date,
                        snapshot = state.snapshot,
                        plannedWorkouts = plannedWorkouts[date].orEmpty(),
                        today = today,
                        onSelectPlannedWorkout = onSelectPlannedWorkout,
                        onSelectSession = onSelectSession,
                        modifier =
                            Modifier.heightIn(max = maxDetailHeight).testTag(CALENDAR_DAY_TAG),
                        bottomInset = innerPadding.calculateBottomPadding(),
                    ) {
                        if (date >= today) {
                            AddButton(stringResource(R.string.planned_new)) { onPlanWorkout(date) }
                        }
                        if (tracksBodyWeight) {
                            BodyWeightRows(
                                entries = TrainingCalendarModel.bodyWeightsOn(date, bodyWeights),
                                unit = state.weightUnit,
                                canAdd = date <= today,
                                onSelect = { editedWeight = it },
                                onAdd = { isAddingWeight = true },
                            )
                        }
                    }
                }
            }
        }
    }

    if (isAddingWeight) {
        BodyWeightEditorSheet(
            store,
            entry = null,
            onDismiss = { isAddingWeight = false },
            day = selectedDate,
        )
    }
    editedWeight?.let { entry ->
        BodyWeightEditorSheet(store, entry = entry, onDismiss = { editedWeight = null })
    }
}

const val CALENDAR_LIST_TAG = "calendar-list"
const val CALENDAR_DAY_TAG = "calendar-day"
const val CALENDAR_LEGEND_TAG = "calendar-legend"

private const val MAX_VISIBLE_SESSIONS = 2

/** Scroll offset that places the item at [index] in the middle of the list. */
private fun LazyListState.centeringOffset(index: Int): Int {
    val info = layoutInfo
    val visible = info.visibleItemsInfo
    val item =
        visible.firstOrNull { it.index == index }
            ?: visible.firstOrNull { it.contentType == CalendarRow.Week::class }
    return ((item?.size ?: 0) - info.viewportStartOffset - info.viewportEndOffset) / 2
}

/** Scrolls only when the item at [index] is not completely visible. */
private suspend fun LazyListState.reveal(index: Int) {
    val info = layoutInfo
    val item = info.visibleItemsInfo.firstOrNull { it.index == index }
    if (item == null) {
        scrollToItem(index, centeringOffset(index))
        return
    }
    val hidden = item.offset + item.size - info.viewportEndOffset
    if (hidden > 0) scrollBy(hidden.toFloat())
}

/** Workouts of the selected day: as high as needed, with at most two rows before it scrolls. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun SelectedDay(
    date: LocalDate,
    snapshot: GymDataSnapshot,
    plannedWorkouts: List<PlannedWorkout>,
    today: LocalDate,
    onSelectPlannedWorkout: (PlannedWorkout) -> Unit,
    onSelectSession: (WorkoutSession) -> Unit,
    bottomInset: Dp,
    modifier: Modifier = Modifier,
    bodyWeights: @Composable () -> Unit,
) {
    val sessions =
        remember(date, snapshot.sessions) {
            TrainingCalendarModel.sessionsOn(date, snapshot.sessions)
        }
    Column(
        modifier =
            modifier
                .fillMaxWidth()
                .background(MaterialTheme.colorScheme.surface)
                .verticalScroll(rememberScrollState())
                .padding(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 12.dp + bottomInset),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        // The count moves below the date when large fonts leave no room beside it.
        FlowRow(
            modifier = Modifier.fillMaxWidth().semantics(mergeDescendants = true) { heading() },
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Text(
                text = date.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM)),
                style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
            )
            Text(
                text =
                    listOfNotNull(
                            sessions.size
                                .takeIf { it > 0 }
                                ?.let {
                                    pluralStringResource(R.plurals.calendar_workout_count, it, it)
                                },
                            plannedWorkouts.size
                                .takeIf { it > 0 }
                                ?.let { stringResource(R.string.calendar_planned_count, it) },
                        )
                        .joinToString(" · ")
                        .ifEmpty { stringResource(R.string.calendar_no_sessions) },
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        plannedWorkouts.forEach { workout ->
            Surface(
                shape = MaterialTheme.shapes.medium,
                color = MaterialTheme.colorScheme.background,
            ) {
                PlannedWorkoutRow(
                    workout,
                    today,
                    onOpen = { onSelectPlannedWorkout(workout) },
                    showsDay = false,
                )
            }
        }
        if (sessions.size <= MAX_VISIBLE_SESSIONS) {
            SessionRows(sessions, snapshot, onSelectSession)
        } else {
            Box {
                // The first rows are only measured: they set the height in which all rows scroll.
                Column(modifier = Modifier.alpha(0f).clearAndSetSemantics {}) {
                    SessionRows(sessions.take(MAX_VISIBLE_SESSIONS), snapshot, onSelectSession)
                }
                key(date) {
                    Column(
                        modifier = Modifier.matchParentSize().verticalScroll(rememberScrollState())
                    ) {
                        SessionRows(sessions, snapshot, onSelectSession)
                    }
                }
            }
        }
        bodyWeights()
    }
}

/** Body weights of the selected day. Tapping one changes or deletes it. */
@Composable
private fun BodyWeightRows(
    entries: List<BodyWeightEntry>,
    unit: WeightUnit,
    canAdd: Boolean,
    onSelect: (BodyWeightEntry) -> Unit,
    onAdd: () -> Unit,
) {
    val timeFormatter =
        DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).withZone(ZoneId.systemDefault())
    entries.forEach { entry ->
        Surface(
            onClick = { onSelect(entry) },
            shape = MaterialTheme.shapes.medium,
            color = MaterialTheme.colorScheme.background,
        ) {
            Row(
                modifier =
                    Modifier.fillMaxWidth()
                        .heightIn(min = 48.dp)
                        .padding(horizontal = 12.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = stringResource(R.string.body_weight_title),
                        style =
                            MaterialTheme.typography.titleSmall.copy(
                                fontWeight = FontWeight.SemiBold
                            ),
                    )
                    Text(
                        text = timeFormatter.format(entry.measuredAt),
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
                Text(
                    text = AppFormatting.formatWeight(entry.weight, unit = unit),
                    style =
                        MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
                )
                GymChevron()
            }
        }
    }
    if (canAdd) AddButton(stringResource(R.string.body_weight_add), onAdd)
}

@Composable
private fun AddButton(text: String, onClick: () -> Unit) {
    TextButton(onClick = onClick) {
        Icon(
            Icons.Filled.Add,
            contentDescription = null,
            modifier = Modifier.padding(end = 6.dp),
        )
        Text(text)
    }
}

@Composable
private fun SessionRows(
    sessions: List<WorkoutSession>,
    snapshot: GymDataSnapshot,
    onSelectSession: (WorkoutSession) -> Unit,
) {
    val timeFormatter =
        DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).withZone(ZoneId.systemDefault())
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        sessions.forEach { session ->
            Surface(
                onClick = { onSelectSession(session) },
                shape = MaterialTheme.shapes.medium,
                color = MaterialTheme.colorScheme.background,
            ) {
                Row(
                    modifier =
                        Modifier.fillMaxWidth()
                            .heightIn(min = 48.dp)
                            .padding(horizontal = 12.dp, vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            text = workoutTitle(session, snapshot),
                            style =
                                MaterialTheme.typography.titleSmall.copy(
                                    fontWeight = FontWeight.SemiBold
                                ),
                        )
                        Text(
                            text =
                                "${timeFormatter.format(session.startedAt)} · ${pluralStringResource(R.plurals.exercise_count, session.exercises.size, session.exercises.size)} · ${
                                AppFormatting.formatDuration(session.durationSeconds)
                            }",
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                    GymChevron()
                }
            }
        }
    }
}

/** Explains the dots. A screen reader names the meaning with each day instead. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun Legend(hasPlannedWorkouts: Boolean, hasBodyWeights: Boolean) {
    FlowRow(
        modifier =
            Modifier.fillMaxWidth()
                .padding(start = 16.dp, end = 16.dp, top = 8.dp)
                .clearAndSetSemantics { testTag = CALENDAR_LEGEND_TAG },
        horizontalArrangement = Arrangement.spacedBy(20.dp, Alignment.CenterHorizontally),
    ) {
        LegendEntry(stringResource(R.string.session_generic_title)) { TrainingDot() }
        if (hasPlannedWorkouts) {
            LegendEntry(stringResource(R.string.planned_title)) { PlannedMark() }
        }
        if (hasBodyWeights) {
            LegendEntry(stringResource(R.string.body_weight_title)) { BodyWeightDot() }
        }
    }
}

@Composable
private fun LegendEntry(text: String, dot: @Composable () -> Unit) {
    Row(
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        dot()
        Text(
            text = text,
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
    }
}

@Composable
private fun WeekdayRow(labels: List<String>) {
    Row(modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp)) {
        labels.forEach { label ->
            Text(
                text = label,
                style = MaterialTheme.typography.labelSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                textAlign = TextAlign.Center,
                modifier = Modifier.weight(1f),
            )
        }
    }
}

@Composable
private fun MonthTitle(title: CalendarRow.Title) {
    val name =
        remember(title.month) {
            title.month.format(DateTimeFormatter.ofPattern("LLLL yyyy", Locale.getDefault()))
        }
    Row(
        modifier =
            Modifier.fillMaxWidth()
                .padding(start = 4.dp, end = 4.dp, top = 20.dp, bottom = 6.dp)
                .semantics(mergeDescendants = true) { heading() },
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text = name,
            style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold),
            modifier = Modifier.weight(1f),
        )
        if (title.sessionCount > 0) {
            TrainingDot()
        }
        // Nothing can be logged in a coming month yet, so an empty count would say nothing.
        if (title.sessionCount > 0 || !title.isFuture) {
            Text(
                text =
                    pluralStringResource(
                        R.plurals.calendar_workout_count,
                        title.sessionCount,
                        title.sessionCount,
                    ),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

@Composable
private fun WeekRow(
    week: CalendarRow.Week,
    selectedDate: LocalDate?,
    onTapDate: (LocalDate) -> Unit,
) {
    Row(modifier = Modifier.fillMaxWidth()) {
        week.days.forEach { cell ->
            if (cell == null) {
                Spacer(Modifier.weight(1f))
            } else {
                CalendarDay(
                    cell = cell,
                    isSelected = cell.date == selectedDate,
                    onClick = { onTapDate(cell.date) },
                    modifier = Modifier.weight(1f),
                )
            }
        }
    }
}

@Composable
private fun CalendarDay(
    cell: CalendarDayCell,
    isSelected: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val fullDate = cell.date.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.FULL))
    val description =
        when {
            cell.hasSession ->
                "$fullDate, ${pluralStringResource(R.plurals.calendar_workout_count, cell.sessionCount, cell.sessionCount)}"
            cell.isFuture -> fullDate
            else -> stringResource(R.string.calendar_rest_day, fullDate)
        } +
            (if (cell.plannedCount > 0)
                ", ${stringResource(R.string.calendar_planned_count, cell.plannedCount)}"
            else "") +
            if (cell.hasBodyWeight) ", ${stringResource(R.string.body_weight_title)}" else ""

    Column(
        modifier =
            modifier
                .heightIn(min = 48.dp)
                .clip(CircleShape)
                .background(
                    if (isSelected) MaterialTheme.colorScheme.primaryContainer
                    else Color.Transparent
                )
                .selectable(selected = isSelected, role = Role.Button, onClick = onClick)
                .semantics { contentDescription = description }
                .padding(vertical = 6.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Text(
            text = "${cell.date.dayOfMonth}",
            modifier = Modifier.clearAndSetSemantics {},
            style =
                MaterialTheme.typography.bodyMedium.copy(
                    fontWeight =
                        if (cell.isToday || isSelected) FontWeight.Bold else FontWeight.Normal
                ),
            color =
                when {
                    isSelected -> MaterialTheme.colorScheme.onPrimaryContainer
                    cell.isToday -> MaterialTheme.colorScheme.primary
                    cell.isFuture -> MaterialTheme.colorScheme.onSurfaceVariant
                    else -> MaterialTheme.colorScheme.onSurface
                },
        )
        Spacer(Modifier.height(2.dp))
        Row(
            modifier = Modifier.height(7.dp),
            horizontalArrangement = Arrangement.spacedBy(3.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (cell.hasSession) TrainingDot()
            if (cell.plannedCount > 0) PlannedMark()
            if (cell.hasBodyWeight) BodyWeightDot()
        }
    }
}

/** Differs from the dots by its shape, not only by its color. */
@Composable
private fun PlannedMark() {
    Box(
        Modifier.size(7.dp)
            .border(1.5.dp, MaterialTheme.colorScheme.primary, RoundedCornerShape(1.5.dp))
    )
}

@Composable
private fun TrainingDot() {
    val darkTheme = MaterialTheme.colorScheme.background.luminance() < 0.5f
    val color =
        if (darkTheme) GymThemeTokens.CompletedTextDark else GymThemeTokens.CompletedTextLight
    Box(Modifier.size(5.dp).clip(CircleShape).background(color))
}

@Composable
private fun BodyWeightDot() {
    Box(Modifier.size(5.dp).clip(CircleShape).background(MaterialTheme.colorScheme.primary))
}
