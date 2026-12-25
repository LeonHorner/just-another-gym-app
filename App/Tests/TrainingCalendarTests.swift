import Foundation
import GymCore
import Testing

@testable import JustAnotherGymApp

@Suite("TrainingCalendarModel")
struct TrainingCalendarTests {
    private func makeCalendar(firstWeekday: Int) -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        cal.firstWeekday = firstWeekday
        return cal
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12, calendar: Calendar)
        -> Date
    {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    @Test("monthDays aligns leading padding to Monday-first and Sunday-first calendars")
    func monthDaysAlignment() throws {
        // December 2026 starts on Tuesday (weekday == 3).
        let monCal = makeCalendar(firstWeekday: 2)
        let dec2026 = date(2026, 12, 15, calendar: monCal)
        let monSlots = TrainingCalendarModel.monthDays(for: dec2026, calendar: monCal)
        #expect(monSlots.count == 32)  // 1 leading nil (Mon) + 31 days
        #expect(monSlots[0] == nil)
        #expect(monSlots[1] == date(2026, 12, 1, hour: 0, calendar: monCal))
        #expect(monSlots.last == date(2026, 12, 31, hour: 0, calendar: monCal))

        let sunCal = makeCalendar(firstWeekday: 1)
        let sunSlots = TrainingCalendarModel.monthDays(for: dec2026, calendar: sunCal)
        #expect(sunSlots.count == 33)  // 2 leading nils (Sun, Mon) + 31 days
        #expect(sunSlots[0] == nil)
        #expect(sunSlots[1] == nil)
        #expect(sunSlots[2] == date(2026, 12, 1, hour: 0, calendar: sunCal))
    }

    @Test(
        "months cover at least the previous eleven months and the next one",
        arguments: [nil, 11]
    )
    func monthsMinimumRange(firstSessionMonth: Int?) {
        let cal = makeCalendar(firstWeekday: 2)
        let sessions = firstSessionMonth.map {
            [WorkoutSession(startedAt: date(2026, $0, 3, calendar: cal), exercises: [])]
        }

        let months = TrainingCalendarModel.months(
            now: date(2026, 12, 22, calendar: cal),
            sessions: sessions ?? [],
            calendar: cal
        )

        let expected = (1...12).map { date(2026, $0, 1, hour: 0, calendar: cal) }
        #expect(months == expected + [date(2027, 1, 1, hour: 0, calendar: cal)])
    }

    @Test("months reach back to the first session without gaps")
    func monthsReachFirstSession() {
        let cal = makeCalendar(firstWeekday: 2)
        let sessions = [
            WorkoutSession(startedAt: date(2026, 12, 1, calendar: cal), exercises: []),
            WorkoutSession(startedAt: date(2024, 10, 31, calendar: cal), exercises: []),
        ]

        let months = TrainingCalendarModel.months(
            now: date(2026, 12, 22, calendar: cal),
            sessions: sessions,
            calendar: cal
        )

        #expect(months.count == 28)
        #expect(months.first == date(2024, 10, 1, hour: 0, calendar: cal))
        #expect(months.last == date(2027, 1, 1, hour: 0, calendar: cal))
        #expect(months == Array(Set(months)).sorted())
    }

    @Test("months include sessions dated after the next month")
    func monthsIncludeLaterSessions() {
        let cal = makeCalendar(firstWeekday: 2)
        let later = WorkoutSession(startedAt: date(2027, 2, 1, calendar: cal), exercises: [])

        let months = TrainingCalendarModel.months(
            now: date(2026, 12, 22, calendar: cal),
            sessions: [later],
            calendar: cal
        )

        #expect(months.last == date(2027, 2, 1, hour: 0, calendar: cal))
    }

    @Test("rows list every month title followed by its weeks")
    func rowsPerMonth() {
        let cal = makeCalendar(firstWeekday: 2)
        let january = date(2027, 1, 1, hour: 0, calendar: cal)
        let february = date(2027, 2, 1, hour: 0, calendar: cal)

        let rows = TrainingCalendarModel.rows(for: [january, february], calendar: cal)

        // January 2027 needs five weeks, February four.
        #expect(rows.count == 11)
        #expect(rows[0] == .title(month: january))
        #expect(rows[6] == .title(month: february))
        #expect(Set(rows).count == rows.count)
    }

    @Test("each day is in exactly one full week of its own month")
    func rowsContainEachDayOnce() {
        let cal = makeCalendar(firstWeekday: 2)
        let months = [
            date(2026, 12, 1, hour: 0, calendar: cal), date(2027, 1, 1, hour: 0, calendar: cal),
        ]

        let rows = TrainingCalendarModel.rows(for: months, calendar: cal)

        // The week from December 28 to January 3 is split between the two months.
        #expect(rows.filter { $0.contains(date(2026, 12, 31, hour: 0, calendar: cal)) }.count == 1)
        #expect(rows.filter { $0.contains(date(2027, 1, 1, hour: 0, calendar: cal)) }.count == 1)
        let weeks = rows.compactMap { row -> [Date?]? in
            guard case .week(let days) = row else { return nil }
            return days
        }
        #expect(weeks.allSatisfy { $0.count == 7 })
        #expect(weeks.joined().compactMap { $0 }.count == 62)
    }

    @Test("sessionCounts groups sessions by start of day")
    func sessionCountsPerDay() {
        let cal = makeCalendar(firstWeekday: 2)
        let sessions = [
            WorkoutSession(startedAt: date(2026, 12, 10, hour: 8, calendar: cal), exercises: []),
            WorkoutSession(startedAt: date(2026, 12, 10, hour: 19, calendar: cal), exercises: []),
            WorkoutSession(startedAt: date(2026, 11, 29, hour: 10, calendar: cal), exercises: []),
        ]

        let counts = TrainingCalendarModel.sessionCounts(from: sessions, calendar: cal)

        #expect(
            counts == [
                date(2026, 12, 10, hour: 0, calendar: cal): 2,
                date(2026, 11, 29, hour: 0, calendar: cal): 1,
            ]
        )
    }

    @Test("sessions(on:) returns matching day sessions sorted newest first")
    func sessionsForSelectedDay() {
        let cal = makeCalendar(firstWeekday: 2)
        let earlier = WorkoutSession(
            startedAt: date(2026, 12, 21, hour: 9, calendar: cal),
            exercises: []
        )
        let later = WorkoutSession(
            startedAt: date(2026, 12, 21, hour: 18, calendar: cal),
            exercises: []
        )
        let otherDay = WorkoutSession(
            startedAt: date(2026, 12, 20, hour: 18, calendar: cal),
            exercises: []
        )

        let result = TrainingCalendarModel.sessions(
            on: date(2026, 12, 21, hour: 12, calendar: cal),
            from: [earlier, otherDay, later],
            calendar: cal
        )
        #expect(result.map(\.id) == [later.id, earlier.id])
    }

    @Test("weekdaySymbols rotates to match firstWeekday")
    func weekdayRotation() {
        let monCal = makeCalendar(firstWeekday: 2)
        let sunCal = makeCalendar(firstWeekday: 1)
        let monSymbols = TrainingCalendarModel.weekdaySymbols(calendar: monCal)
        let sunSymbols = TrainingCalendarModel.weekdaySymbols(calendar: sunCal)
        #expect(monSymbols.count == 7)
        #expect(sunSymbols.count == 7)
        #expect(monSymbols[0] == sunSymbols[1])
        #expect(monSymbols[6] == sunSymbols[0])
    }

    @Test("body weights mark their day and extend the months")
    func bodyWeights() {
        let cal = makeCalendar(firstWeekday: 2)
        let old = BodyWeightEntry(measuredAt: date(2025, 3, 4, calendar: cal), weight: 80)
        let evening = BodyWeightEntry(
            measuredAt: date(2026, 12, 8, hour: 20, calendar: cal),
            weight: 79
        )
        let morning = BodyWeightEntry(
            measuredAt: date(2026, 12, 8, hour: 7, calendar: cal),
            weight: 79.5
        )
        let entries = [old, evening, morning]
        let day = date(2026, 12, 8, hour: 0, calendar: cal)

        let months = TrainingCalendarModel.months(
            now: date(2026, 12, 22, calendar: cal),
            sessions: [],
            bodyWeights: entries,
            calendar: cal
        )
        #expect(months.first == date(2025, 3, 1, hour: 0, calendar: cal))
        #expect(
            TrainingCalendarModel.weighedDays(from: entries, calendar: cal) == [
                date(2025, 3, 4, hour: 0, calendar: cal), day,
            ]
        )
        #expect(
            TrainingCalendarModel.bodyWeights(on: day, from: entries, calendar: cal) == [
                morning, evening,
            ]
        )
    }
}
