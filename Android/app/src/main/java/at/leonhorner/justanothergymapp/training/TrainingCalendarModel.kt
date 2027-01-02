package at.leonhorner.justanothergymapp.training

import at.leonhorner.justanothergymapp.core.model.BodyWeightEntry
import at.leonhorner.justanothergymapp.core.model.PlannedWorkout
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.dated
import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.YearMonth
import java.time.ZoneId
import java.time.format.TextStyle
import java.util.Locale

data class CalendarDayCell(
    val date: LocalDate,
    val isToday: Boolean,
    val sessionCount: Int,
    val isFuture: Boolean = false,
    val hasBodyWeight: Boolean = false,
    val plannedCount: Int = 0,
) {
    val hasSession: Boolean
        get() = sessionCount > 0
}

/**
 * Row of the scrolling calendar. Weeks are rows of their own, so that the calendar can center a
 * day.
 */
sealed interface CalendarRow {
    /** Stable identity of the row while the calendar scrolls and changes. */
    val key: String

    data class Title(val month: YearMonth, val sessionCount: Int, val isFuture: Boolean) :
        CalendarRow {
        override val key
            get() = "$month"
    }

    /** Seven slots; slots that belong to a neighboring month are `null`. */
    data class Week(val month: YearMonth, val index: Int, val days: List<CalendarDayCell?>) :
        CalendarRow {
        override val key
            get() = "$month/$index"

        fun contains(date: LocalDate): Boolean = days.any { it?.date == date }
    }
}

/** Pure JVM helper for the weekly summary strip and monthly training calendar. */
object TrainingCalendarModel {
    /** Months before the current one that the calendar always offers, even without workouts. */
    private const val MINIMUM_PAST_MONTHS = 11L

    /** Months after the current one, so that today is not stuck at the bottom edge. */
    private const val FUTURE_MONTHS = 1L

    private fun sessionCounts(sessions: List<WorkoutSession>, zoneId: ZoneId): Map<LocalDate, Int> =
        sessions.groupingBy { it.startedAt.atZone(zoneId).toLocalDate() }.eachCount()

    fun sessionsOn(
        date: LocalDate,
        sessions: List<WorkoutSession>,
        zoneId: ZoneId = ZoneId.systemDefault(),
    ): List<WorkoutSession> =
        sessions
            .filter { it.startedAt.atZone(zoneId).toLocalDate() == date }
            .sortedByDescending { it.startedAt }

    /** Body weights of [date], oldest first. */
    fun bodyWeightsOn(
        date: LocalDate,
        entries: List<BodyWeightEntry>,
        zoneId: ZoneId = ZoneId.systemDefault(),
    ): List<BodyWeightEntry> =
        entries
            .filter { it.measuredAt.atZone(zoneId).toLocalDate() == date }
            .sortedBy { it.measuredAt }

    /** Open planned workouts by their day. */
    fun plannedWorkoutsByDay(workouts: List<PlannedWorkout>): Map<LocalDate, List<PlannedWorkout>> =
        workouts.dated.groupBy { requireNotNull(it.day) { "Dated workouts have a day" } }

    fun currentWeekDays(
        now: Instant,
        sessions: List<WorkoutSession>,
        zoneId: ZoneId = ZoneId.systemDefault(),
        firstDayOfWeek: DayOfWeek = DayOfWeek.MONDAY,
    ): List<CalendarDayCell> {
        val today = now.atZone(zoneId).toLocalDate()
        val counts = sessionCounts(sessions, zoneId)
        val delta = (today.dayOfWeek.value - firstDayOfWeek.value + 7) % 7
        val weekStart = today.minusDays(delta.toLong())
        return (0 until 7).map { offset ->
            val date = weekStart.plusDays(offset.toLong())
            CalendarDayCell(
                date = date,
                isToday = date == today,
                sessionCount = counts[date] ?: 0,
            )
        }
    }

    /**
     * Consecutive months the calendar scrolls through, oldest first. Covers every workout, body
     * weight and planned day, the current month, the next one and at least the eleven months
     * before.
     */
    fun months(
        now: Instant,
        sessions: List<WorkoutSession>,
        zoneId: ZoneId = ZoneId.systemDefault(),
        bodyWeights: List<BodyWeightEntry> = emptyList(),
        plannedDays: Collection<LocalDate> = emptyList(),
    ): List<YearMonth> {
        val current = YearMonth.from(now.atZone(zoneId))
        val used =
            (sessions.map { it.startedAt } + bodyWeights.map { it.measuredAt }).map {
                YearMonth.from(it.atZone(zoneId))
            } + plannedDays.map { YearMonth.from(it) }
        val first = (used + current.minusMonths(MINIMUM_PAST_MONTHS)).min()
        val last = (used + current.plusMonths(FUTURE_MONTHS)).max()
        return generateSequence(first) { it.plusMonths(1) }.takeWhile { it <= last }.toList()
    }

    /** Title and weeks of all [months] in the order the calendar shows them. */
    fun rows(
        months: List<YearMonth>,
        now: Instant,
        sessions: List<WorkoutSession>,
        zoneId: ZoneId = ZoneId.systemDefault(),
        firstDayOfWeek: DayOfWeek = DayOfWeek.MONDAY,
        bodyWeights: List<BodyWeightEntry> = emptyList(),
        plannedWorkouts: Map<LocalDate, List<PlannedWorkout>> = emptyMap(),
    ): List<CalendarRow> {
        val currentMonth = YearMonth.from(now.atZone(zoneId))
        val weighedDays = bodyWeights.map { it.measuredAt.atZone(zoneId).toLocalDate() }.toSet()
        val sessionsByMonth = sessions.groupBy { YearMonth.from(it.startedAt.atZone(zoneId)) }
        return months.flatMap { month ->
            val monthSessions = sessionsByMonth[month].orEmpty()
            val weeks =
                monthGrid(
                        month,
                        now,
                        monthSessions,
                        zoneId,
                        firstDayOfWeek,
                        weighedDays,
                        plannedWorkouts,
                    )
                    .chunked(7)
                    .mapIndexed { index, days -> CalendarRow.Week(month, index, days) }
            listOf(CalendarRow.Title(month, monthSessions.size, isFuture = month > currentMonth)) +
                weeks
        }
    }

    /** Whole weeks of [month]; slots that belong to a neighboring month are `null`. */
    fun monthGrid(
        month: YearMonth,
        now: Instant,
        sessions: List<WorkoutSession>,
        zoneId: ZoneId = ZoneId.systemDefault(),
        firstDayOfWeek: DayOfWeek = DayOfWeek.MONDAY,
        weighedDays: Set<LocalDate> = emptySet(),
        plannedWorkouts: Map<LocalDate, List<PlannedWorkout>> = emptyMap(),
    ): List<CalendarDayCell?> {
        val today = now.atZone(zoneId).toLocalDate()
        val counts = sessionCounts(sessions, zoneId)
        val leadingSlots = (month.atDay(1).dayOfWeek.value - firstDayOfWeek.value + 7) % 7
        val days =
            (1..month.lengthOfMonth()).map { day ->
                val date = month.atDay(day)
                CalendarDayCell(
                    date = date,
                    isToday = date == today,
                    sessionCount = counts[date] ?: 0,
                    isFuture = date > today,
                    hasBodyWeight = date in weighedDays,
                    plannedCount = plannedWorkouts[date].orEmpty().size,
                )
            }
        val trailingSlots = (7 - (leadingSlots + days.size) % 7) % 7
        return List(leadingSlots) { null } + days + List(trailingSlots) { null }
    }

    fun weekdayLabels(
        firstDayOfWeek: DayOfWeek = DayOfWeek.MONDAY,
        locale: Locale = Locale.getDefault(),
    ): List<String> =
        (0 until 7).map { offset ->
            firstDayOfWeek.plus(offset.toLong()).getDisplayName(TextStyle.SHORT, locale).take(2)
        }
}
