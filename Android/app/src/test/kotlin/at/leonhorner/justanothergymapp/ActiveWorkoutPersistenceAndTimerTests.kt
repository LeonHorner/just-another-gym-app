package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.progression.ProgressionRationale
import at.leonhorner.justanothergymapp.training.ActiveExerciseItem
import at.leonhorner.justanothergymapp.training.ActiveSetRow
import at.leonhorner.justanothergymapp.training.ActiveWorkoutController
import at.leonhorner.justanothergymapp.training.ActiveWorkoutDraft
import at.leonhorner.justanothergymapp.training.ActiveWorkoutDraftStore
import at.leonhorner.justanothergymapp.training.RestTimerContext
import at.leonhorner.justanothergymapp.training.RestTimerController
import at.leonhorner.justanothergymapp.training.RestTimerState
import at.leonhorner.justanothergymapp.training.TrainingCalendarModel
import java.io.File
import java.time.Instant
import java.time.LocalDate
import java.time.YearMonth
import java.time.ZoneId
import java.util.UUID
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNotNull
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir

class ActiveWorkoutPersistenceAndTimerTests {
    @Test
    fun draftStoreRoundTripsAndHandlesCorruptionAndClear(@TempDir tempDir: File) {
        val file = File(tempDir, "active-workout-draft.json")
        val draftStore = ActiveWorkoutDraftStore(file)
        assertNull(draftStore.load())

        val start = Instant.parse("2026-12-22T09:00:00Z")
        val draft =
            ActiveWorkoutDraft(
                sessionId = UUID.randomUUID(),
                title = "Push Day",
                planVersionId = UUID.randomUUID(),
                trainingDayId = UUID.randomUUID(),
                gymId = UUID.randomUUID(),
                startedAt = start,
                selectedExerciseIndex = 0,
                exercises =
                    listOf(
                        ActiveExerciseItem(
                            exerciseId = UUID.randomUUID(),
                            variantId = UUID.randomUUID(),
                            repRange = RepRange(8, 12),
                            plannedSets = 3,
                            restSeconds = 90,
                            note = "Keep elbows tucked",
                            rationale = ProgressionRationale.HoldAndAddRep,
                            sets =
                                listOf(
                                    ActiveSetRow(
                                        type = SetType.warmUp,
                                        weight = 40.0,
                                        reps = 8,
                                        isCompleted = true,
                                    ),
                                    ActiveSetRow(
                                        type = SetType.working,
                                        weight = 80.0,
                                        reps = 10,
                                        suggestedWeight = 80.0,
                                        suggestedReps = 10,
                                        isCompleted = false,
                                    ),
                                ),
                        )
                    ),
                restTimerState =
                    RestTimerState.Running(
                        context = RestTimerContext("Bench Press", "Set 2", "80 kg × 10"),
                        endTime = start.plusSeconds(120),
                        totalSeconds = 90,
                    ),
            )

        draftStore.save(draft)
        val loaded = draftStore.load()
        assertNotNull(loaded)
        assertEquals(draft.sessionId, loaded!!.sessionId)
        assertEquals("Push Day", loaded.title)
        assertEquals(2, loaded.exercises.single().sets.size)
        assertTrue(loaded.restTimerState is RestTimerState.Running)

        val restoredController = ActiveWorkoutController.restore(loaded) { start.plusSeconds(60) }
        assertEquals(draft.sessionId, restoredController.state.value.sessionId)
        assertEquals("Keep elbows tucked", restoredController.state.value.exercises.single().note)

        // Corrupt JSON returns null gracefully without throwing
        file.writeText("{not valid json")
        assertNull(draftStore.load())

        draftStore.clear()
        assertFalse(file.exists())
    }

    @Test
    fun aDraftThatCannotBeWrittenLeavesTheFormerOne(@TempDir tempDir: File) {
        val draftStore = ActiveWorkoutDraftStore(File(tempDir, "draft.json"))
        val former =
            ActiveWorkoutDraft(
                sessionId = UUID.randomUUID(),
                title = "Push Day",
                startedAt = Instant.parse("2026-12-22T09:00:00Z"),
            )
        draftStore.save(former)
        File(tempDir, "draft.json.tmp/blocker").mkdirs()

        draftStore.save(former.copy(title = "Pull Day"))

        assertEquals(former, draftStore.load())
    }

    @Test
    fun restTimerRestoresRunningExpiredAdjustAndDismiss() {
        var clock = Instant.parse("2026-12-22T10:00:00Z")
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.Unconfined)
        val timer = RestTimerController(now = { clock }, scope = scope)
        val ctx = RestTimerContext("Squat", "Set 2", "100 kg × 8")

        // Restore still-running timer with 45s remaining
        timer.restorePersistedState(
            RestTimerState.Running(ctx, endTime = clock.plusSeconds(45), totalSeconds = 90)
        )
        assertTrue(timer.snapshot.value.state is RestTimerState.Running)
        assertEquals(45, timer.snapshot.value.remainingSeconds)

        // Adjust +15s extends endTime and remaining seconds
        timer.adjust(15)
        assertEquals(60, timer.snapshot.value.remainingSeconds)

        // Advance clock past expiry -> transitions to Finished
        clock = clock.plusSeconds(61)
        timer.evaluateTick()
        assertTrue(timer.snapshot.value.state is RestTimerState.Finished)
        assertEquals(1, timer.snapshot.value.finishedAnnouncementCount)

        // Extending a Finished timer restarts it
        timer.adjust(30)
        assertTrue(timer.snapshot.value.state is RestTimerState.Running)
        assertEquals(30, timer.snapshot.value.remainingSeconds)

        // Restoring an already-expired persisted timer transitions immediately to Finished
        val restoredExpired = RestTimerController(now = { clock }, scope = scope)
        restoredExpired.restorePersistedState(
            RestTimerState.Running(ctx, endTime = clock.minusSeconds(10), totalSeconds = 90)
        )
        assertTrue(restoredExpired.snapshot.value.state is RestTimerState.Finished)

        timer.cancelAndDismiss()
        assertTrue(timer.snapshot.value.state is RestTimerState.Idle)
    }

    @Test
    fun restTimerCanBeStartedAgainAfterItWasSkipped() {
        var clock = Instant.parse("2026-12-22T10:00:00Z")
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.Unconfined)
        val timer = RestTimerController(now = { clock }, scope = scope)
        val context = RestTimerContext("Squat", "Set 2/3", "100 kg × 8")
        timer.startTimer(context, 90)
        clock = clock.plusSeconds(10)
        timer.cancelAndDismiss()

        timer.startTimer(context, 90)

        assertTrue(timer.snapshot.value.state is RestTimerState.Running)
        assertEquals(90, timer.snapshot.value.remainingSeconds)
        assertEquals(0, timer.snapshot.value.finishedAnnouncementCount)
        timer.cancelAndDismiss()
    }

    @Test
    fun trainingCalendarMarksSessionDaysInWeekAndMonth() {
        val zone = ZoneId.of("UTC")
        val today = LocalDate.of(2026, 12, 22) // Tuesday
        val now = today.atTime(12, 0).atZone(zone).toInstant()
        val sessions =
            listOf(
                WorkoutSession(
                    startedAt = LocalDate.of(2026, 12, 21).atTime(18, 0).atZone(zone).toInstant()
                ),
                WorkoutSession(
                    startedAt = LocalDate.of(2026, 12, 22).atTime(9, 0).atZone(zone).toInstant()
                ),
                WorkoutSession(
                    startedAt = LocalDate.of(2026, 12, 5).atTime(10, 0).atZone(zone).toInstant()
                ),
            )

        val week = TrainingCalendarModel.currentWeekDays(now, sessions, zone)
        assertEquals(7, week.size)
        assertTrue(week[0].hasSession) // Monday Dec 21
        assertTrue(week[1].hasSession) // Tuesday Dec 22
        assertTrue(week[1].isToday)
        assertFalse(week[2].hasSession)

        val month = TrainingCalendarModel.monthGrid(YearMonth.of(2026, 12), now, sessions, zone)
        assertTrue(
            month.filterNotNull().any { it.date == LocalDate.of(2026, 12, 5) && it.hasSession }
        )
        assertTrue(month.filterNotNull().any { it.date == today && it.isToday && it.hasSession })
    }
}
