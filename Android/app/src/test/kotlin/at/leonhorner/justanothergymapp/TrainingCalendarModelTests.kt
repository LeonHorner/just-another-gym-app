package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.core.model.BodyWeightEntry
import at.leonhorner.justanothergymapp.core.model.PlannedWorkout
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.training.CalendarRow
import at.leonhorner.justanothergymapp.training.TrainingCalendarModel
import java.time.Instant
import java.time.LocalDate
import java.time.YearMonth
import java.time.ZoneId
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Test

class TrainingCalendarModelTests {
    private val zone = ZoneId.of("UTC")
    private val now = noon(2026, 12, 22)

    private fun noon(year: Int, month: Int, day: Int): Instant =
        LocalDate.of(year, month, day).atTime(12, 0).atZone(zone).toInstant()

    @Test
    fun monthsCoverThePreviousElevenMonthsAndTheNextOneWithoutSessions() {
        val months = TrainingCalendarModel.months(now, emptyList(), zone)

        assertEquals(13, months.size)
        assertEquals(YearMonth.of(2026, 1), months.first())
        assertEquals(YearMonth.of(2027, 1), months.last())
    }

    @Test
    fun monthsKeepTheMinimumRangeWhenTheFirstSessionIsRecent() {
        val sessions = listOf(WorkoutSession(startedAt = noon(2026, 11, 3)))

        val months = TrainingCalendarModel.months(now, sessions, zone)

        assertEquals(YearMonth.of(2026, 1), months.first())
    }

    @Test
    fun monthsReachBackToTheFirstSessionWithoutGaps() {
        val sessions =
            listOf(
                WorkoutSession(startedAt = noon(2026, 12, 1)),
                WorkoutSession(startedAt = noon(2024, 10, 31)),
            )

        val months = TrainingCalendarModel.months(now, sessions, zone)

        assertEquals(YearMonth.of(2024, 10), months.first())
        assertEquals(YearMonth.of(2027, 1), months.last())
        assertEquals(28, months.size)
        assertEquals(months.distinct().sorted(), months)
    }

    @Test
    fun monthsIncludeSessionsDatedAfterTheNextMonth() {
        val sessions = listOf(WorkoutSession(startedAt = noon(2027, 2, 1)))

        val months = TrainingCalendarModel.months(now, sessions, zone)

        assertEquals(YearMonth.of(2027, 2), months.last())
    }

    @Test
    fun monthGridLeavesDaysOfOtherMonthsEmptyAndFillsWholeWeeks() {
        // December 2026 starts on a Tuesday and ends on a Thursday.
        val grid = TrainingCalendarModel.monthGrid(YearMonth.of(2026, 12), now, emptyList(), zone)

        assertEquals(35, grid.size)
        assertNull(grid[0])
        assertEquals(LocalDate.of(2026, 12, 1), grid[1]?.date)
        assertEquals(LocalDate.of(2026, 12, 31), grid[31]?.date)
        assertEquals(listOf(null, null, null), grid.takeLast(3))
    }

    @Test
    fun monthGridUsesOnlyTheWeeksTheMonthNeeds() {
        // February 2027 fills exactly four weeks, August 2026 needs six.
        assertEquals(
            28,
            TrainingCalendarModel.monthGrid(YearMonth.of(2027, 2), now, emptyList(), zone).size,
        )
        assertEquals(
            42,
            TrainingCalendarModel.monthGrid(YearMonth.of(2026, 8), now, emptyList(), zone).size,
        )
    }

    @Test
    fun rowsListEveryMonthTitleFollowedByItsWeeks() {
        val months = listOf(YearMonth.of(2027, 1), YearMonth.of(2027, 2))

        val rows = TrainingCalendarModel.rows(months, now, emptyList(), zone)

        // January 2027 needs five weeks, February four.
        assertEquals(listOf(0, 6), rows.indices.filter { rows[it] is CalendarRow.Title })
        assertEquals(11, rows.size)
        assertEquals(rows.size, rows.map { it.key }.distinct().size)
    }

    @Test
    fun rowsContainEachDayExactlyOnceInItsOwnMonth() {
        val months = listOf(YearMonth.of(2026, 12), YearMonth.of(2027, 1))

        val weeks =
            TrainingCalendarModel.rows(months, now, emptyList(), zone)
                .filterIsInstance<CalendarRow.Week>()

        // The week from December 28 to January 3 is split between the two months.
        assertEquals(1, weeks.count { it.contains(LocalDate.of(2026, 12, 31)) })
        assertEquals(1, weeks.count { it.contains(LocalDate.of(2027, 1, 1)) })
        assertEquals(62, weeks.sumOf { it.days.filterNotNull().size })
        assertEquals(setOf(7), weeks.map { it.days.size }.toSet())
    }

    @Test
    fun monthGridMarksOnlyDaysAfterTodayAsFuture() {
        val days =
            TrainingCalendarModel.monthGrid(YearMonth.of(2026, 12), now, emptyList(), zone)
                .filterNotNull()

        assertEquals((23..31).toList(), days.filter { it.isFuture }.map { it.date.dayOfMonth })
    }

    @Test
    fun monthGridCountsAllSessionsOfADay() {
        val sessions =
            listOf(
                WorkoutSession(startedAt = noon(2026, 12, 10)),
                WorkoutSession(startedAt = noon(2026, 12, 10).plusSeconds(3600)),
                WorkoutSession(startedAt = noon(2026, 11, 10)),
            )

        val days =
            TrainingCalendarModel.monthGrid(YearMonth.of(2026, 12), now, sessions, zone)
                .filterNotNull()

        assertEquals(2, days.single { it.date == LocalDate.of(2026, 12, 10) }.sessionCount)
        assertEquals(2, days.sumOf { it.sessionCount })
    }

    @Test
    fun bodyWeightsMarkTheirDayAndExtendTheMonths() {
        val old = BodyWeightEntry(measuredAt = noon(2025, 3, 4), weight = 80.0)
        val evening =
            BodyWeightEntry(measuredAt = noon(2026, 12, 8).plusSeconds(3600), weight = 79.0)
        val morning =
            BodyWeightEntry(measuredAt = noon(2026, 12, 8).minusSeconds(3600), weight = 79.5)
        val entries = listOf(old, evening, morning)

        val months = TrainingCalendarModel.months(now, emptyList(), zone, entries)
        val marked =
            TrainingCalendarModel.rows(months, now, emptyList(), zone, bodyWeights = entries)
                .filterIsInstance<CalendarRow.Week>()
                .flatMap { it.days }
                .filter { it?.hasBodyWeight == true }

        assertEquals(YearMonth.of(2025, 3), months.first())
        assertEquals(
            listOf(LocalDate.of(2025, 3, 4), LocalDate.of(2026, 12, 8)),
            marked.map { it?.date },
        )
        assertEquals(listOf(0, 0), marked.map { it?.sessionCount })
        assertEquals(
            listOf(morning, evening),
            TrainingCalendarModel.bodyWeightsOn(LocalDate.of(2026, 12, 8), entries, zone),
        )
    }

    @Test
    fun openPlannedWorkoutsAreOnTheirDayAndExtendTheMonths() {
        val day = LocalDate.of(2027, 4, 2)
        val workouts =
            listOf(
                PlannedWorkout(name = "Hotel", day = day, createdAt = now),
                PlannedWorkout(name = "Park", createdAt = now),
                PlannedWorkout(name = "Done", day = day, createdAt = now, completedAt = now),
            )
        val planned = TrainingCalendarModel.plannedWorkoutsByDay(workouts)

        val months =
            TrainingCalendarModel.months(now, emptyList(), zone, plannedDays = planned.keys)
        val grid =
            TrainingCalendarModel.monthGrid(
                YearMonth.of(2027, 4),
                now,
                emptyList(),
                zone,
                plannedWorkouts = planned,
            )

        assertEquals(mapOf(day to listOf(workouts[0])), planned)
        assertEquals(YearMonth.of(2027, 4), months.last())
        assertEquals(1, grid.filterNotNull().single { it.date == day }.plannedCount)
        assertEquals(1, grid.filterNotNull().sumOf { it.plannedCount })
    }
}
