package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.training.WorkoutNotificationPresentation
import at.leonhorner.justanothergymapp.training.WorkoutNotificationService.Companion.PHASE_READY
import at.leonhorner.justanothergymapp.training.WorkoutNotificationService.Companion.PHASE_RESTING
import at.leonhorner.justanothergymapp.training.WorkoutNotificationService.Companion.PHASE_REST_FINISHED
import at.leonhorner.justanothergymapp.training.WorkoutNotificationService.Companion.PHASE_WORKOUT_COMPLETE
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class WorkoutLiveUpdateTests {
    private val allPhases =
        listOf(PHASE_READY, PHASE_RESTING, PHASE_REST_FINISHED, PHASE_WORKOUT_COMPLETE)

    @Test
    fun everyPhaseIsAnUncoloredLiveUpdateWhenAllowed() {
        for (phase in allPhases) {
            val presentation = presentation(phase)

            assertTrue(presentation.requestsPromotion, phase)
            assertFalse(presentation.isColorized, phase)
        }
    }

    @Test
    fun withoutLiveUpdatesOnlyARunningRestOrFinishedWorkoutIsColored() {
        for (phase in allPhases) {
            val presentation = presentation(phase, canPostLiveUpdates = false)

            assertFalse(presentation.requestsPromotion, phase)
            assertEquals(
                phase == PHASE_RESTING || phase == PHASE_WORKOUT_COMPLETE,
                presentation.isColorized,
                phase,
            )
        }
    }

    @Test
    fun aDismissedLiveUpdateIsNotPromotedAgain() {
        val presentation = presentation(PHASE_RESTING, wasDismissed = true)

        assertFalse(presentation.requestsPromotion)
        assertTrue(presentation.isColorized)
    }

    @Test
    fun theChipLeavesARunningRestToTheCountdown() {
        assertNull(presentation(PHASE_RESTING).chipText)
    }

    @Test
    fun theChipShowsZeroWhenTheRestIsOver() {
        assertEquals("0:00", presentation(PHASE_REST_FINISHED).chipText)
    }

    @Test
    fun theChipShowsTheSetProgressOutsideOfARest() {
        assertEquals("3/12", presentation(PHASE_READY, completedSets = 3, totalSets = 12).chipText)
        assertEquals(
            "12/12",
            presentation(PHASE_WORKOUT_COMPLETE, completedSets = 12, totalSets = 12).chipText,
        )
    }

    @Test
    fun theChipShowsOnlyTheIconWithoutPlannedSets() {
        assertNull(presentation(PHASE_READY, completedSets = 0, totalSets = 0).chipText)
    }

    @Test
    fun theAlertAboutTheEndOfARestStaysOnlyWhileTheRestIsFinished() {
        for (phase in allPhases) {
            assertEquals(
                phase == PHASE_REST_FINISHED,
                presentation(phase).keepsFinishedAlert,
                phase,
            )
        }
    }

    private fun presentation(
        phase: String,
        completedSets: Int = 1,
        totalSets: Int = 4,
        canPostLiveUpdates: Boolean = true,
        wasDismissed: Boolean = false,
    ) =
        WorkoutNotificationPresentation.of(
            phase,
            completedSets,
            totalSets,
            canPostLiveUpdates,
            wasDismissed,
        )
}
