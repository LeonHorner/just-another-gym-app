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

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12, calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    @Test("monthDays aligns leading padding to Monday-first and Sunday-first calendars")
    func monthDaysAlignment() throws {
        // December 2026 starts on Tuesday (weekday == 3).
        let monCal = makeCalendar(firstWeekday: 2)
        let dec2026 = date(2026, 12, 15, calendar: monCal)
        let monSlots = TrainingCalendarModel.monthDays(for: dec2026, calendar: monCal)
        #expect(monSlots.count == 32) // 1 leading nil (Mon) + 31 days
        #expect(monSlots[0] == nil)
        #expect(monSlots[1] == date(2026, 12, 1, hour: 0, calendar: monCal))
        #expect(monSlots.last == date(2026, 12, 31, hour: 0, calendar: monCal))

        let sunCal = makeCalendar(firstWeekday: 1)
        let sunSlots = TrainingCalendarModel.monthDays(for: dec2026, calendar: sunCal)
        #expect(sunSlots.count == 33) // 2 leading nils (Sun, Mon) + 31 days
        #expect(sunSlots[0] == nil)
        #expect(sunSlots[1] == nil)
        #expect(sunSlots[2] == date(2026, 12, 1, hour: 0, calendar: sunCal))
    }

    @Test("trainedDays filters to the active month and normalizes to start of day")
    func trainedDaysFiltering() {
        let cal = makeCalendar(firstWeekday: 2)
        let dec10Morning = date(2026, 12, 10, hour: 8, calendar: cal)
        let dec10Evening = date(2026, 12, 10, hour: 19, calendar: cal)
        let dec21 = date(2026, 12, 21, hour: 18, calendar: cal)
        let nov29 = date(2026, 11, 29, hour: 10, calendar: cal)

        let sessions = [
            WorkoutSession(startedAt: dec10Morning, exercises: []),
            WorkoutSession(startedAt: dec10Evening, exercises: []),
            WorkoutSession(startedAt: dec21, exercises: []),
            WorkoutSession(startedAt: nov29, exercises: []),
        ]

        let trained = TrainingCalendarModel.trainedDays(
            inMonthOf: date(2026, 12, 1, calendar: cal),
            from: sessions,
            calendar: cal
        )
        #expect(trained.count == 2)
        #expect(trained.contains(date(2026, 12, 10, hour: 0, calendar: cal)))
        #expect(trained.contains(date(2026, 12, 21, hour: 0, calendar: cal)))
        #expect(!trained.contains(date(2026, 11, 29, hour: 0, calendar: cal)))
    }

    @Test("sessions(on:) returns matching day sessions sorted newest first")
    func sessionsForSelectedDay() {
        let cal = makeCalendar(firstWeekday: 2)
        let earlier = WorkoutSession(startedAt: date(2026, 12, 21, hour: 9, calendar: cal), exercises: [])
        let later = WorkoutSession(startedAt: date(2026, 12, 21, hour: 18, calendar: cal), exercises: [])
        let otherDay = WorkoutSession(startedAt: date(2026, 12, 20, hour: 18, calendar: cal), exercises: [])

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
}
