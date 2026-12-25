import Foundation

/// What the stored data holds that the last backup does not.
public enum BackupStatus {
    /// The number of workouts that ended after the last backup. Without a backup these are all workouts.
    public static func workoutsNotInBackup(_ sessions: [WorkoutSession], lastBackupAt: Date?) -> Int
    {
        guard let lastBackupAt else { return sessions.count }
        return sessions.filter { session in
            // A workout that was still running during the backup is not in it either.
            let endedAt = session.startedAt.addingTimeInterval(
                TimeInterval(session.durationSeconds ?? 0)
            )
            return endedAt > lastBackupAt
        }.count
    }
}
