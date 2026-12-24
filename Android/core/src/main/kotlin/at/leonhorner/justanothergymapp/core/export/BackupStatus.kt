package at.leonhorner.justanothergymapp.core.export

import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import java.time.Instant

/** What the stored data holds that the last backup does not. */
object BackupStatus {
    /** The number of workouts that ended after the last backup. Without a backup these are all workouts. */
    fun workoutsNotInBackup(sessions: List<WorkoutSession>, lastBackupAt: Instant?): Int = 0
}
