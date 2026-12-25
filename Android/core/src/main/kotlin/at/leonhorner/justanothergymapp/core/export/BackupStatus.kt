package at.leonhorner.justanothergymapp.core.export

import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import java.time.Instant

/** What the stored data holds that the last backup does not. */
object BackupStatus {
    /**
     * The number of workouts that ended after the last backup. Without a backup these are all
     * workouts.
     */
    fun workoutsNotInBackup(sessions: List<WorkoutSession>, lastBackupAt: Instant?): Int {
        if (lastBackupAt == null) return sessions.size
        // A workout that was still running during the backup is not in it either.
        return sessions.count {
            it.startedAt.plusSeconds((it.durationSeconds ?: 0).toLong()).isAfter(lastBackupAt)
        }
    }
}
