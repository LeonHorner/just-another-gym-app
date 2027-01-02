package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.export.BackupCodec
import at.leonhorner.justanothergymapp.core.export.BackupException
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.core.model.PlanCycle
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.PlannedWorkout
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.completed
import at.leonhorner.justanothergymapp.core.model.dated
import at.leonhorner.justanothergymapp.core.model.upcoming
import java.time.Instant
import java.time.LocalDate
import java.util.UUID
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class PlannedWorkoutTests {
    private val now = Instant.parse("2027-01-03T10:00:00Z")

    private fun aWorkout(
        name: String,
        day: String? = null,
        createdAt: Instant = now,
        completedAt: Instant? = null,
    ) =
        PlannedWorkout(
            name = name,
            day = day?.let(LocalDate::parse),
            createdAt = createdAt,
            completedAt = completedAt,
        )

    @Test
    fun homeOffersTodayAndLaterFirstThenWorkoutsWithoutADayThenPassedDays() {
        val workouts =
            listOf(
                aWorkout("Long ago", day = "2026-12-20"),
                aWorkout("Later", day = "2027-01-08"),
                aWorkout("Second flexible", createdAt = now.plusSeconds(60)),
                aWorkout("Yesterday", day = "2027-01-02"),
                aWorkout("Today", day = "2027-01-03"),
                aWorkout("Flexible"),
                aWorkout("Done", day = "2027-01-03", completedAt = now),
            )

        assertEquals(
            listOf("Today", "Later", "Flexible", "Second flexible", "Yesterday", "Long ago"),
            workouts.upcoming(LocalDate.parse("2027-01-03")).map { it.name },
        )
        assertEquals(
            listOf("Long ago", "Yesterday", "Today", "Later"),
            workouts.dated.map { it.name },
        )
        assertEquals(listOf("Done"), workouts.completed.map { it.name })
    }

    @Test
    fun aFinishedSessionCompletesTheWorkoutAtTheEndOfTheSession() {
        val session = WorkoutSession(name = "Hotel", startedAt = now, durationSeconds = 1800)
        val workout = aWorkout("Hotel").completedWith(session)

        assertTrue(workout.isCompleted)
        assertEquals(now.plusSeconds(1800), workout.completedAt)
        assertEquals(session.id, workout.completedSessionId)
    }

    @Test
    fun planningADoneWorkoutAgainKeepsItsContentButNeitherDayNorCompletion() {
        val workout =
            aWorkout("Hotel", day = "2027-01-03")
                .copy(
                    gymId = UUID.randomUUID(),
                    note = "Dumbbells up to 20 kg",
                    exercises =
                        listOf(
                            PlanExercise(UUID.randomUUID(), 3, RepRange.STRENGTH, supersetGroup = 1)
                        ),
                )
        val done = workout.completedWith(WorkoutSession(startedAt = now))
        val copyId = UUID.randomUUID()

        assertEquals(
            workout.copy(id = copyId, day = null, createdAt = now.plusSeconds(60)),
            done.duplicated(createdAt = now.plusSeconds(60), id = copyId),
        )
    }

    @Test
    fun aSessionOfAPlannedWorkoutLeavesTheCycleOfAPlanUnchanged() {
        val days = listOf(TrainingDay(name = "Push"), TrainingDay(name = "Pull"))
        val plan = Plan(name = "Plan", versions = listOf(PlanVersion(createdAt = now, days = days)))
        val session = WorkoutSession(name = "Push", startedAt = now.plusSeconds(60))

        assertEquals(
            PlanCycle.status(plan, emptyList()),
            PlanCycle.status(plan, listOf(session)),
        )
    }

    @Test
    fun aBackupKeepsPlannedWorkoutsAndTheNameOfTheirSessions() {
        val session = WorkoutSession(name = "Hotel", startedAt = now, durationSeconds = 60)
        val open =
            aWorkout("Arms", day = "2027-01-05")
                .copy(
                    gymId = UUID.randomUUID(),
                    note = "Short",
                    exercises =
                        listOf(
                            PlanExercise(
                                exerciseId = UUID.randomUUID(),
                                sets = 3,
                                repRange = RepRange.ENDURANCE,
                                restSeconds = 60,
                                supersetGroup = 1,
                                note = "Slow",
                                warmUpSets = 1,
                            )
                        ),
                )
        val snapshot =
            GymDataSnapshot(
                sessions = listOf(session),
                plannedWorkouts = listOf(open, aWorkout("Hotel").completedWith(session)),
            )

        val raw = BackupCodec.export(snapshot, now)

        assertEquals(snapshot, BackupCodec.decode(raw).snapshot)
        assertTrue(raw.contains("\"day\": \"2027-01-05\""))
    }

    @Test
    fun aBackupWithAnInvalidDayIsRejected() {
        val raw =
            BackupCodec.export(
                GymDataSnapshot(plannedWorkouts = listOf(aWorkout("Arms", day = "2027-01-05"))),
                now,
            )

        for (text in listOf("2027-02-29", "2027-1-5", "2027-01-05T10:00:00Z", "")) {
            assertThrows(BackupException.InvalidJson::class.java) {
                BackupCodec.decode(raw.replace("2027-01-05", text))
            }
        }
    }

    @Test
    fun anImportAddsOnlyPlannedWorkoutsWithANewId() {
        val known = aWorkout("Known")
        val raw =
            BackupCodec.export(
                GymDataSnapshot(plannedWorkouts = listOf(known, aWorkout("New"), known)),
                now,
            )

        val preview =
            BackupCodec.previewImport(raw, GymDataSnapshot(plannedWorkouts = listOf(known)))

        assertEquals(listOf("New"), preview.addedPlannedWorkouts.map { it.name })
        assertEquals(1, preview.skippedPlannedWorkoutCount)
        assertEquals(1, preview.totalAdditions)
    }
}
