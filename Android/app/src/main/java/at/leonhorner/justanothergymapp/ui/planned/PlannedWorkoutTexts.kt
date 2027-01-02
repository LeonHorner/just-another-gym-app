package at.leonhorner.justanothergymapp.ui.planned

import androidx.compose.runtime.Composable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import at.leonhorner.justanothergymapp.R
import at.leonhorner.justanothergymapp.core.model.PlannedWorkout
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale
import java.util.UUID

/** Planned single workout that is running; null without a workout and for every other one. */
val LocalRunningPlannedWorkoutId = staticCompositionLocalOf<UUID?> { null }

/** Starts a planned single workout in its gym, or asks first when another workout is running. */
val LocalStartPlannedWorkout = staticCompositionLocalOf<(PlannedWorkout) -> Unit> { {} }

/** "Today", or the weekday and the date, with the year only when it is another one. */
@Composable
internal fun plannedDay(day: LocalDate, today: LocalDate): String =
    if (day == today) stringResource(R.string.calendar_today)
    else formatPlannedDay(day, today, LocalConfiguration.current.locales[0])

internal fun formatPlannedDay(day: LocalDate, today: LocalDate, locale: Locale): String {
    val isGerman = locale.language == Locale.GERMAN.language
    val pattern =
        when {
            day.year == today.year -> if (isGerman) "EEE, d. MMM" else "EEE, MMM d"
            else -> if (isGerman) "EEE, d. MMM yyyy" else "EEE, MMM d, yyyy"
        }
    return day.format(DateTimeFormatter.ofPattern(pattern, locale))
}

@Composable
internal fun plannedWorkoutSummary(
    workout: PlannedWorkout,
    today: LocalDate,
    showsDay: Boolean = true,
): String {
    val count = workout.exercises.size
    val exercises = pluralStringResource(R.plurals.exercise_count, count, count)
    if (!showsDay) return exercises
    val day = workout.day?.let { plannedDay(it, today) } ?: stringResource(R.string.planned_undated)
    return "$day · $exercises"
}
