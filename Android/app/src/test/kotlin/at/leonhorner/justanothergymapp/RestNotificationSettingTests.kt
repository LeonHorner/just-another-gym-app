package at.leonhorner.justanothergymapp

import android.app.Application
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.data.RestNotificationSettings
import at.leonhorner.justanothergymapp.data.RestNotificationSound
import at.leonhorner.justanothergymapp.training.ActiveWorkoutDraftStore
import at.leonhorner.justanothergymapp.training.ActiveWorkoutSessionManager
import at.leonhorner.justanothergymapp.training.PendingWorkoutStart
import at.leonhorner.justanothergymapp.training.RestTimerContext
import at.leonhorner.justanothergymapp.training.RestTimerState
import at.leonhorner.justanothergymapp.training.WorkoutNotificationService
import java.io.File
import java.time.Instant
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

/** Which alert the end of a rest asks for. The setting changes only after the rest has started. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
class RestNotificationSettingTests {
    @get:Rule val folder = TemporaryFolder()

    private val application = RuntimeEnvironment.getApplication()
    private var now = Instant.ofEpochSecond(1_800_000_000)
    private var settings = RestNotificationSettings()
    private val manager by lazy {
        ActiveWorkoutSessionManager(
            application,
            GymStore(GymLocalStorage(folder.root), LocalMediaStorage(folder.root), { now }),
            ActiveWorkoutDraftStore(File(folder.root, "draft.json")),
            restNotification = { settings },
        )
    }

    @After fun endWorkout() = manager.discardWorkout()

    /** The sound of the alerts requested when a rest ends with [changed] settings. */
    private fun alertsAtTheEndOfARest(
        changed: RestNotificationSettings,
        isAppOpen: Boolean = false,
    ): List<String> {
        manager.requestStart(PendingWorkoutStart.Free(null, "Free workout"))
        if (isAppOpen) manager.onAppResumed() else manager.onAppBackgrounded()
        manager.restTimer.startTimer(RestTimerContext("Row", "Set 2/3", ""), seconds = 60)
        settings = changed
        shadowOf(application).clearStartedServices()

        now = now.plusSeconds(60)
        manager.restTimer.evaluateTick()

        assertTrue(manager.restTimer.snapshot.value.state is RestTimerState.Finished)
        val updates = generateSequence { shadowOf(application).nextStartedService }.toList()
        assertEquals(
            WorkoutNotificationService.PHASE_REST_FINISHED,
            updates.last().getStringExtra(WorkoutNotificationService.EXTRA_PHASE),
        )
        return updates.mapNotNull {
            it.getStringExtra(WorkoutNotificationService.EXTRA_FINISHED_ALERT)
        }
    }

    @Test
    fun theAlertUsesTheChosenSound() {
        val silent = RestNotificationSettings(sound = RestNotificationSound.SILENT)
        assertEquals(listOf("standard"), alertsAtTheEndOfARest(RestNotificationSettings()))
        manager.discardWorkout()
        assertEquals(listOf("silent"), alertsAtTheEndOfARest(silent))
    }

    @Test
    fun turnedOffTheRestEndsWithoutAnAlert() {
        assertEquals(
            emptyList<String>(),
            alertsAtTheEndOfARest(RestNotificationSettings(isOn = false)),
        )
    }

    @Test
    fun theOpenAppNeedsNoAlert() {
        assertEquals(
            emptyList<String>(),
            alertsAtTheEndOfARest(RestNotificationSettings(), isAppOpen = true),
        )
    }
}
