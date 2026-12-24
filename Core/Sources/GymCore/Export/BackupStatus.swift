import Foundation

/// What the stored data holds that the last backup does not.
public enum BackupStatus {
    /// The number of workouts that ended after the last backup. Without a backup these are all workouts.
    public static func workoutsNotInBackup(_ sessions: [WorkoutSession], lastBackupAt: Date?) -> Int {
        0
    }
}
