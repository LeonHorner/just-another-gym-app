import Foundation
import Testing

@testable import GymCore

@Suite("Backup status")
struct BackupStatusTests {
    private let lastBackup = Date(timeIntervalSince1970: 1_800_000_000)

    /// A workout of one hour that ends `seconds` after the last backup.
    private func aWorkout(endingAfterBackupBy seconds: TimeInterval) -> WorkoutSession {
        WorkoutSession(
            startedAt: lastBackup.addingTimeInterval(seconds - 3600),
            durationSeconds: 3600
        )
    }

    @Test("without a backup every workout is counted")
    func countsEveryWorkoutWithoutBackup() {
        let workouts = [
            aWorkout(endingAfterBackupBy: -86_400), aWorkout(endingAfterBackupBy: 86_400),
        ]

        #expect(BackupStatus.workoutsNotInBackup(workouts, lastBackupAt: nil) == 2)
    }

    @Test(
        "a workout is counted when it ended after the last backup",
        arguments: [
            (-1.0, 0),
            (0.0, 0),
            (1.0, 1),
        ]
    )
    func countsWorkoutsThatEndedAfterBackup(secondsAfterBackup: TimeInterval, expected: Int) {
        let workouts = [aWorkout(endingAfterBackupBy: secondsAfterBackup)]

        #expect(BackupStatus.workoutsNotInBackup(workouts, lastBackupAt: lastBackup) == expected)
    }

    @Test("a workout without a duration is counted by its start")
    func countsWorkoutWithoutDurationByStart() {
        let workouts = [
            WorkoutSession(startedAt: lastBackup.addingTimeInterval(-1)),
            WorkoutSession(startedAt: lastBackup.addingTimeInterval(1)),
        ]

        #expect(BackupStatus.workoutsNotInBackup(workouts, lastBackupAt: lastBackup) == 1)
    }

    @Test("only the workouts after the last backup are counted")
    func countsOnlyWorkoutsAfterBackup() {
        let workouts = [
            aWorkout(endingAfterBackupBy: -86_400),
            aWorkout(endingAfterBackupBy: 3600),
            aWorkout(endingAfterBackupBy: 86_400),
        ]

        #expect(BackupStatus.workoutsNotInBackup(workouts, lastBackupAt: lastBackup) == 2)
    }

    @Test("nothing is counted without workouts")
    func countsNothingWithoutWorkouts() {
        #expect(BackupStatus.workoutsNotInBackup([], lastBackupAt: nil) == 0)
        #expect(BackupStatus.workoutsNotInBackup([], lastBackupAt: lastBackup) == 0)
    }
}
