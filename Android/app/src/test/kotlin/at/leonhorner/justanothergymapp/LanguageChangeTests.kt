package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.training.PendingWorkoutStart
import at.leonhorner.justanothergymapp.training.WorkoutNotificationService
import java.util.UUID
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

/** Changing the language during a workout. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = GymApplication::class, qualifiers = "en-rUS")
class LanguageChangeTests {
    private val app
        get() = RuntimeEnvironment.getApplication() as GymApplication

    @After fun endWorkout() = app.sessionManager.discardWorkout()

    private fun changeToGerman() {
        RuntimeEnvironment.setQualifiers("de-rDE")
        shadowOf(app).clearStartedServices()
        // Every change of the language recreates the activity.
        Robolectric.buildActivity(MainActivity::class.java).create()
    }

    private fun lastNotificationExtra(key: String): String? = generateSequence {
        shadowOf(app).nextStartedService
    }
        .lastOrNull { it.action == WorkoutNotificationService.ACTION_UPDATE }
        ?.getStringExtra(key)

    @Test
    fun theTitleOfAFreeWorkoutAndTheNotificationFollowTheLanguage() {
        app.sessionManager.requestStart(PendingWorkoutStart.Free(null, "Free workout"))

        changeToGerman()

        val workout = app.sessionManager.activeController.value!!.state.value
        assertEquals("Freies Training", workout.title)
        assertEquals(
            "Freies Training",
            lastNotificationExtra(WorkoutNotificationService.EXTRA_EXERCISE_NAME),
        )
    }

    @Test
    fun thePlanDayKeepsItsNameWhileTheNotificationFollowsTheLanguage() {
        val exercise = app.store.state.value.snapshot.exercises.first { it.name == "Bench Press" }
        val day =
            TrainingDay(
                name = "Push",
                exercises =
                    listOf(
                        PlanExercise(
                            exercise.id,
                            sets = 3,
                            repRange = RepRange(8, 12),
                        )
                    ),
            )
        app.sessionManager.requestStart(
            PendingWorkoutStart.PlanDay(UUID.randomUUID(), day, gymId = null)
        )

        changeToGerman()

        assertEquals("Push", app.sessionManager.activeController.value!!.state.value.title)
        assertEquals(
            "Satz 1/3",
            lastNotificationExtra(WorkoutNotificationService.EXTRA_SET_LABEL),
        )
    }
}
