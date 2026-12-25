package at.leonhorner.justanothergymapp.ui.training

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CalendarMonth
import androidx.compose.material.icons.filled.Check
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.ui.components.GymEmptyStateCard
import at.leonhorner.justanothergymapp.ui.components.GymFullScreenSheet
import at.leonhorner.justanothergymapp.ui.components.GymIconBadge
import at.leonhorner.justanothergymapp.ui.components.GymListRow
import at.leonhorner.justanothergymapp.ui.components.GymSectionCard
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

/** All logged workouts, newest first. */
@Composable
fun WorkoutHistorySheet(store: GymStore, onDismiss: () -> Unit) {
    val state by store.state.collectAsState()
    val sessions =
        remember(state.snapshot.sessions) {
            state.snapshot.sessions.sortedByDescending { it.startedAt }
        }
    var openedSession by remember { mutableStateOf<WorkoutSession?>(null) }

    GymFullScreenSheet(
        title = stringResource(R.string.settings_manage_workouts),
        onDismiss = onDismiss,
    ) { innerPadding ->
        if (sessions.isEmpty()) {
            GymEmptyStateCard(
                icon = Icons.Filled.CalendarMonth,
                title = stringResource(R.string.history_empty_title),
                subtitle = stringResource(R.string.history_empty_subtitle),
                modifier = Modifier.fillMaxSize().padding(innerPadding),
            )
        } else {
            LazyColumn(
                modifier = Modifier.fillMaxSize().padding(innerPadding),
                contentPadding = PaddingValues(16.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                items(sessions, key = { it.id }) { session ->
                    SessionCard(session, state.snapshot, onClick = { openedSession = session })
                }
            }
        }
    }

    openedSession?.let { session ->
        SessionDetailSheet(store = store, session = session, onDismiss = { openedSession = null })
    }
}

/** Card that summarizes a logged workout and opens it. */
@Composable
fun SessionCard(session: WorkoutSession, snapshot: GymDataSnapshot, onClick: () -> Unit) {
    val dateFormatter = remember {
        DateTimeFormatter.ofLocalizedDateTime(FormatStyle.MEDIUM, FormatStyle.SHORT)
            .withZone(ZoneId.systemDefault())
    }
    val exerciseCount =
        pluralStringResource(
            R.plurals.exercise_count,
            session.exercises.size,
            session.exercises.size,
        )
    GymSectionCard(contentPadding = PaddingValues(0.dp)) {
        GymListRow(
            title = workoutTitle(session, snapshot),
            subtitle =
                "${dateFormatter.format(session.startedAt)}\n$exerciseCount · ${AppFormatting.formatDuration(session.durationSeconds)}",
            onClick = onClick,
            leading = {
                GymIconBadge(
                    icon = Icons.Filled.Check,
                    containerColor = MaterialTheme.colorScheme.tertiaryContainer,
                    contentColor = MaterialTheme.colorScheme.onTertiaryContainer,
                    size = 40.dp,
                )
            },
        )
    }
}
