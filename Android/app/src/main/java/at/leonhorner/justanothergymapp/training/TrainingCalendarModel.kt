package at.leonhorner.justanothergymapp.training

import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.YearMonth
import java.time.ZoneId
import java.time.format.TextStyle
import java.util.Locale

data class CalendarDayCell(
    val date: LocalDate,
    val isInCurrentMonth: Boolean,
    val isToday: Boolean,
    val hasSession: Boolean,
)

/** Pure JVM helper for the weekly summary strip and monthly training calendar. */
object TrainingCalendarModel {
    fun trainedDates(
        sessions: List<WorkoutSession>,
        zoneId: ZoneId = ZoneId.systemDefault(),
    ): Set<LocalDate> = sessions.map { it.startedAt.atZone(zoneId).toLocalDate() }.toSet()

    fun sessionsOn(
        date: LocalDate,
        sessions: List<WorkoutSession>,
        zoneId: ZoneId = ZoneId.systemDefault(),
    ): List<WorkoutSession> = sessions
        .filter { it.startedAt.atZone(zoneId).toLocalDate() == date }
        .sortedByDescending { it.startedAt }

    fun currentWeekDays(
        now: Instant,
        sessions: List<WorkoutSession>,
        zoneId: ZoneId = ZoneId.systemDefault(),
        firstDayOfWeek: DayOfWeek = DayOfWeek.MONDAY,
    ): List<CalendarDayCell> {
        val today = now.atZone(zoneId).toLocalDate()
        val trained = trainedDates(sessions, zoneId)
        val delta = (today.dayOfWeek.value - firstDayOfWeek.value + 7) % 7
        val weekStart = today.minusDays(delta.toLong())
        return (0 until 7).map { offset ->
            val date = weekStart.plusDays(offset.toLong())
            CalendarDayCell(
                date = date,
                isInCurrentMonth = date.month == today.month,
                isToday = date == today,
                hasSession = date in trained,
            )
        }
    }

    fun monthGrid(
        month: YearMonth,
        now: Instant,
        sessions: List<WorkoutSession>,
        zoneId: ZoneId = ZoneId.systemDefault(),
        firstDayOfWeek: DayOfWeek = DayOfWeek.MONDAY,
    ): List<CalendarDayCell> {
        val today = now.atZone(zoneId).toLocalDate()
        val trained = trainedDates(sessions, zoneId)
        val firstOfMonth = month.atDay(1)
        val leadingOffset = (firstOfMonth.dayOfWeek.value - firstDayOfWeek.value + 7) % 7
        val gridStart = firstOfMonth.minusDays(leadingOffset.toLong())
        val totalCells = if (leadingOffset + month.lengthOfMonth() > 35) 42 else 35

        return (0 until totalCells).map { offset ->
            val date = gridStart.plusDays(offset.toLong())
            CalendarDayCell(
                date = date,
                isInCurrentMonth = YearMonth.from(date) == month,
                isToday = date == today,
                hasSession = date in trained,
            )
        }
    }

    fun weekdayLabels(
        firstDayOfWeek: DayOfWeek = DayOfWeek.MONDAY,
        locale: Locale = Locale.getDefault(),
    ): List<String> = (0 until 7).map { offset ->
        firstDayOfWeek.plus(offset.toLong()).getDisplayName(TextStyle.SHORT, locale).take(2)
    }
}
