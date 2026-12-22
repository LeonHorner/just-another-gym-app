package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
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
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.training.CalendarDayCell
import at.leonhorner.justanothergymapp.training.TrainingCalendarModel
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import at.leonhorner.justanothergymapp.ui.theme.GymThemeTokens
import java.time.LocalDate
import java.time.YearMonth
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TrainingCalendarSheet(
    store: GymStore,
    onSelectSession: (WorkoutSession) -> Unit,
    onDismiss: () -> Unit,
) {
    val state by store.state.collectAsState()
    val today = remember { store.now().atZone(ZoneId.systemDefault()).toLocalDate() }
    var selectedDate by remember { mutableStateOf(today) }

    val months = remember(state.snapshot.sessions) {
        TrainingCalendarModel.months(store.now(), state.snapshot.sessions)
    }
    val currentMonthIndex = months.indexOf(YearMonth.from(today))
    val monthListState = rememberLazyListState(initialFirstVisibleItemIndex = currentMonthIndex)
    val scope = rememberCoroutineScope()
    val weekdayLabels = remember { TrainingCalendarModel.weekdayLabels() }
    val selectedSessions = remember(selectedDate, state.snapshot.sessions) {
        TrainingCalendarModel.sessionsOn(selectedDate, state.snapshot.sessions)
    }
    val timeFormatter = DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).withZone(ZoneId.systemDefault())

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Surface(modifier = Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
            Scaffold(
                topBar = {
                    TopAppBar(
                        title = { Text(stringResource(R.string.calendar_title)) },
                        navigationIcon = {
                            IconButton(onClick = onDismiss) {
                                Icon(Icons.Filled.Close, contentDescription = stringResource(R.string.common_close))
                            }
                        },
                        actions = {
                            TextButton(
                                onClick = {
                                    selectedDate = today
                                    scope.launch { monthListState.animateScrollToItem(currentMonthIndex) }
                                },
                            ) {
                                Text(stringResource(R.string.calendar_today))
                            }
                        },
                    )
                },
            ) { innerPadding ->
                Column(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(innerPadding),
                ) {
                    WeekdayRow(weekdayLabels)
                    HorizontalDivider()
                    LazyColumn(
                        state = monthListState,
                        modifier = Modifier
                            .fillMaxWidth()
                            .weight(0.65f),
                        contentPadding = PaddingValues(horizontal = 16.dp, vertical = 12.dp),
                        verticalArrangement = Arrangement.spacedBy(20.dp),
                    ) {
                        items(months, key = { it.toString() }) { month ->
                            val grid = remember(month, state.snapshot.sessions) {
                                TrainingCalendarModel.monthGrid(month, store.now(), state.snapshot.sessions)
                            }
                            CalendarMonth(
                                month = month,
                                grid = grid,
                                selectedDate = selectedDate,
                                onSelectDate = { selectedDate = it },
                            )
                        }
                    }
                    HorizontalDivider()
                    LazyColumn(
                        modifier = Modifier
                            .fillMaxWidth()
                            .weight(0.35f),
                        contentPadding = PaddingValues(16.dp),
                        verticalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        item {
                            Text(
                                text = selectedDate.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM)),
                                style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
                                modifier = Modifier.padding(start = 4.dp),
                            )
                        }

                        if (selectedSessions.isEmpty()) {
                            item {
                                GymSectionCard {
                                    Text(
                                        text = stringResource(R.string.calendar_no_sessions),
                                        style = MaterialTheme.typography.bodySmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    )
                                }
                            }
                        } else {
                            items(selectedSessions, key = { it.id }) { session ->
                                GymSectionCard(modifier = Modifier.clickable { onSelectSession(session) }) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        verticalAlignment = Alignment.CenterVertically,
                                    ) {
                                        Column(modifier = Modifier.weight(1f)) {
                                            Text(
                                                text = workoutTitle(session, state.snapshot),
                                                style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold),
                                            )
                                            Text(
                                                text = "${timeFormatter.format(session.startedAt)} · ${stringResource(R.string.home_exercise_count, session.exercises.size)} · ${
                                                    AppFormatting.formatDuration(session.durationSeconds)
                                                }",
                                                style = MaterialTheme.typography.bodySmall,
                                                color = MaterialTheme.colorScheme.onSurfaceVariant,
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
}

@Composable
private fun WeekdayRow(labels: List<String>) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp, vertical = 8.dp),
    ) {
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
private fun CalendarMonth(
    month: YearMonth,
    grid: List<CalendarDayCell?>,
    selectedDate: LocalDate,
    onSelectDate: (LocalDate) -> Unit,
) {
    val title = remember(month) {
        month.format(DateTimeFormatter.ofPattern("LLLL yyyy", Locale.getDefault()))
    }
    val sessionCount = grid.sumOf { it?.sessionCount ?: 0 }

    Column(modifier = Modifier.fillMaxWidth()) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 4.dp)
                .semantics(mergeDescendants = true) { heading() },
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = title,
                style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold),
                modifier = Modifier.weight(1f),
            )
            if (sessionCount > 0) {
                TrainingDot(visible = true)
            }
            Text(
                text = pluralStringResource(R.plurals.calendar_workout_count, sessionCount, sessionCount),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        Spacer(Modifier.height(6.dp))
        grid.chunked(7).forEach { week ->
            Row(modifier = Modifier.fillMaxWidth()) {
                week.forEach { cell ->
                    if (cell == null) {
                        Spacer(Modifier.weight(1f))
                    } else {
                        CalendarDay(
                            cell = cell,
                            isSelected = cell.date == selectedDate,
                            onClick = { onSelectDate(cell.date) },
                            modifier = Modifier.weight(1f),
                        )
                    }
                }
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
    val description = if (cell.hasSession) {
        "$fullDate, ${pluralStringResource(R.plurals.calendar_workout_count, cell.sessionCount, cell.sessionCount)}"
    } else {
        stringResource(R.string.calendar_rest_day, fullDate)
    }

    Column(
        modifier = modifier
            .heightIn(min = 48.dp)
            .clip(CircleShape)
            .background(if (isSelected) MaterialTheme.colorScheme.primaryContainer else Color.Transparent)
            .selectable(selected = isSelected, role = Role.Button, onClick = onClick)
            .semantics { contentDescription = description }
            .padding(vertical = 6.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Text(
            text = "${cell.date.dayOfMonth}",
            modifier = Modifier.clearAndSetSemantics {},
            style = MaterialTheme.typography.bodyMedium.copy(
                fontWeight = if (cell.isToday || isSelected) FontWeight.Bold else FontWeight.Normal,
            ),
            color = when {
                isSelected -> MaterialTheme.colorScheme.onPrimaryContainer
                cell.isToday -> MaterialTheme.colorScheme.primary
                else -> MaterialTheme.colorScheme.onSurface
            },
        )
        Spacer(Modifier.height(2.dp))
        TrainingDot(visible = cell.hasSession)
    }
}

@Composable
private fun TrainingDot(visible: Boolean) {
    val darkTheme = MaterialTheme.colorScheme.background.luminance() < 0.5f
    val color = if (darkTheme) GymThemeTokens.CompletedTextDark else GymThemeTokens.CompletedTextLight
    Box(
        modifier = Modifier
            .size(5.dp)
            .clip(CircleShape)
            .background(if (visible) color else Color.Transparent),
    )
}
