import Foundation
import Testing

@testable import GymCore

private let now = Date(timeIntervalSince1970: 1_799_000_000)  // 2027-01-03

private func aWorkout(
    _ name: String,
    day: String? = nil,
    createdAt: Date = now,
    completedAt: Date? = nil
) -> PlannedWorkout {
    PlannedWorkout(
        name: name,
        day: day.flatMap(CalendarDay.init),
        createdAt: createdAt,
        completedAt: completedAt
    )
}

private func calendar(_ timeZone: String) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: timeZone)!
    return calendar
}

@Suite("Planned workouts")
struct PlannedWorkoutTests {
    // MARK: - Calendar day

    @Test(
        "reads only existing days written as yyyy-MM-dd",
        arguments: [
            ("2027-01-05", true), ("2028-02-29", true), ("2027-02-29", false),
            ("2027-13-01", false),
            ("2027-1-5", false), ("2027-01-05T10:00:00Z", false), ("+027-01-05", false),
            ("", false),
        ]
    )
    func parsesDays(text: String, isValid: Bool) {
        #expect(CalendarDay(text)?.text == (isValid ? text : nil))
    }

    @Test("a day is the one of the time zone and starts there")
    func usesTimeZone() throws {
        let lateEvening = try #require(BackupCodec.parseISO8601("2027-01-04T23:30:00Z"))

        #expect(CalendarDay(lateEvening, calendar: calendar("UTC")).text == "2027-01-04")
        let vienna = calendar("Europe/Vienna")
        let day = CalendarDay(lateEvening, calendar: vienna)
        #expect(day.text == "2027-01-05")
        #expect(day.start(in: vienna) == BackupCodec.parseISO8601("2027-01-04T23:00:00Z"))
    }

    @Test("a day keeps its date when the device uses another calendar")
    func otherCalendar() throws {
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = .gmt
        let day = try #require(CalendarDay("2027-01-05"))

        #expect(CalendarDay(day.start(in: buddhist), calendar: buddhist) == day)
    }

    // MARK: - Order

    @Test("home offers today and later first, then workouts without a day, then passed days")
    func upcomingOrder() throws {
        let workouts = [
            aWorkout("Long ago", day: "2026-12-20"),
            aWorkout("Later", day: "2027-01-08"),
            aWorkout("Second flexible", createdAt: now.addingTimeInterval(60)),
            aWorkout("Yesterday", day: "2027-01-02"),
            aWorkout("Today", day: "2027-01-03"),
            aWorkout("Flexible"),
            aWorkout("Done", day: "2027-01-03", completedAt: now),
        ]
        let today = try #require(CalendarDay("2027-01-03"))

        #expect(
            workouts.upcoming(today: today).map(\.name) == [
                "Today", "Later", "Flexible", "Second flexible", "Yesterday", "Long ago",
            ]
        )
        #expect(workouts.dated.map(\.name) == ["Long ago", "Yesterday", "Today", "Later"])
        #expect(workouts.completed.map(\.name) == ["Done"])
    }

    // MARK: - Completion

    @Test("a finished session completes the workout at the end of the session")
    func completion() {
        let session = WorkoutSession(name: "Hotel", startedAt: now, durationSeconds: 1800)
        let workout = aWorkout("Hotel").completed(with: session)

        #expect(workout.isCompleted)
        #expect(workout.completedAt == now.addingTimeInterval(1800))
        #expect(workout.completedSessionId == session.id)
    }

    @Test("planning a done workout again keeps its content but neither day nor completion")
    func duplication() {
        var workout = aWorkout("Hotel", day: "2027-01-03", completedAt: now)
        workout.gymId = UUID()
        workout.note = "Dumbbells up to 20 kg"
        workout.exercises = [
            PlanExercise(exerciseId: UUID(), sets: 3, repRange: .strength, supersetGroup: 1)
        ]
        let later = now.addingTimeInterval(60)
        let copy = workout.duplicated(createdAt: later)

        #expect(copy.id != workout.id)
        #expect(copy.day == nil)
        #expect(!copy.isCompleted)
        #expect(copy.createdAt == later)
        #expect(copy.name == workout.name)
        #expect(copy.gymId == workout.gymId)
        #expect(copy.note == workout.note)
        #expect(copy.exercises == workout.exercises)
    }

    @Test("a session of a planned workout leaves the cycle of a plan unchanged")
    func cycleIsolation() {
        let days = [TrainingDay(name: "Push"), TrainingDay(name: "Pull")]
        let plan = Plan(name: "Plan", versions: [PlanVersion(createdAt: now, days: days)])
        let session = WorkoutSession(name: "Push", startedAt: now.addingTimeInterval(60))

        #expect(
            PlanCycle.status(of: plan, sessions: [session])
                == PlanCycle.status(of: plan, sessions: [])
        )
    }

    // MARK: - Backup

    @Test("a backup keeps planned workouts and the name of their sessions")
    func backupRoundTrip() throws {
        let session = WorkoutSession(name: "Hotel", startedAt: now, durationSeconds: 60)
        var open = aWorkout("Arms", day: "2027-01-05")
        open.gymId = UUID()
        open.note = "Short"
        open.exercises = [
            PlanExercise(
                exerciseId: UUID(),
                sets: 3,
                repRange: .endurance,
                restSeconds: 60,
                supersetGroup: 1,
                note: "Slow",
                warmUpSets: 1
            )
        ]
        let snapshot = GymDataSnapshot(
            sessions: [session],
            plannedWorkouts: [open, aWorkout("Hotel").completed(with: session)]
        )

        let data = try BackupCodec.export(snapshot: snapshot, exportedAt: now)

        #expect(try BackupCodec.decode(data).snapshot == snapshot)
        #expect(String(decoding: data, as: UTF8.self).contains("\"day\" : \"2027-01-05\""))
    }

    @Test("an import adds only planned workouts with a new id")
    func importPreview() throws {
        let known = aWorkout("Known")
        let data = try BackupCodec.export(
            snapshot: GymDataSnapshot(plannedWorkouts: [known, aWorkout("New"), known]),
            exportedAt: now
        )
        let preview = try BackupCodec.previewImport(
            data: data,
            existing: GymDataSnapshot(plannedWorkouts: [known])
        )

        #expect(preview.addedPlannedWorkouts.map(\.name) == ["New"])
        #expect(preview.skippedPlannedWorkoutCount == 1)
        #expect(preview.totalAdditions == 1)
        #expect(preview.totalSkipped == 1)
    }
}
