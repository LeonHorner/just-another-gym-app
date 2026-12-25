package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.export.BackupStatus
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import java.time.Instant
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test
import org.junit.jupiter.params.ParameterizedTest
import org.junit.jupiter.params.provider.CsvSource

class BackupStatusTests {
    private val lastBackup: Instant = Instant.parse("2027-01-15T08:00:00Z")

    /** A workout of one hour that ends [endingAfterBackupBy] seconds after the last backup. */
    private fun aWorkout(endingAfterBackupBy: Long): WorkoutSession =
        WorkoutSession(
            startedAt = lastBackup.plusSeconds(endingAfterBackupBy - 3600),
            durationSeconds = 3600,
        )

    @Test
    fun withoutABackupEveryWorkoutIsCounted() {
        val workouts =
            listOf(aWorkout(endingAfterBackupBy = -86_400), aWorkout(endingAfterBackupBy = 86_400))

        assertEquals(2, BackupStatus.workoutsNotInBackup(workouts, lastBackupAt = null))
    }

    @ParameterizedTest
    @CsvSource("-1, 0", "0, 0", "1, 1")
    fun aWorkoutIsCountedWhenItEndedAfterTheLastBackup(secondsAfterBackup: Long, expected: Int) {
        val workouts = listOf(aWorkout(endingAfterBackupBy = secondsAfterBackup))

        assertEquals(
            expected,
            BackupStatus.workoutsNotInBackup(workouts, lastBackupAt = lastBackup),
        )
    }

    @Test
    fun aWorkoutWithoutADurationIsCountedByItsStart() {
        val workouts =
            listOf(
                WorkoutSession(startedAt = lastBackup.minusSeconds(1)),
                WorkoutSession(startedAt = lastBackup.plusSeconds(1)),
            )

        assertEquals(1, BackupStatus.workoutsNotInBackup(workouts, lastBackupAt = lastBackup))
    }

    @Test
    fun onlyTheWorkoutsAfterTheLastBackupAreCounted() {
        val workouts =
            listOf(
                aWorkout(endingAfterBackupBy = -86_400),
                aWorkout(endingAfterBackupBy = 3600),
                aWorkout(endingAfterBackupBy = 86_400),
            )

        assertEquals(2, BackupStatus.workoutsNotInBackup(workouts, lastBackupAt = lastBackup))
    }

    @Test
    fun nothingIsCountedWithoutWorkouts() {
        assertEquals(0, BackupStatus.workoutsNotInBackup(emptyList(), lastBackupAt = null))
        assertEquals(0, BackupStatus.workoutsNotInBackup(emptyList(), lastBackupAt = lastBackup))
    }
}
