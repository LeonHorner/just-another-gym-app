package at.leonhorner.justanothergymapp

import android.app.Application
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.Plate
import at.leonhorner.justanothergymapp.core.model.PlateLoading
import at.leonhorner.justanothergymapp.core.model.PlateSet
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.core.model.assignedPlateSet
import at.leonhorner.justanothergymapp.core.model.savingPlateSet
import at.leonhorner.justanothergymapp.data.AppPreferences
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.InMemoryPreferenceBackend
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.training.ActiveWorkoutDraftStore
import at.leonhorner.justanothergymapp.training.ActiveWorkoutSessionManager
import at.leonhorner.justanothergymapp.ui.AppShell
import at.leonhorner.justanothergymapp.ui.theme.JustAnotherGymAppTheme
import java.io.File
import java.time.Instant
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** The last session was 85 kg with a 20 kg bar, so the next set needs 32.5 kg per side. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "en-rUS-w393dp-h852dp-xhdpi")
class PlateCalculatorUiTests {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @get:Rule val folder = TemporaryFolder()

    private lateinit var store: GymStore
    private lateinit var variant: Variant

    private val gym
        get() = store.state.value.snapshot.gyms.single()

    private fun startWorkout(vararg plateSets: PlateSet) {
        store =
            GymStore(
                GymLocalStorage(folder.root),
                LocalMediaStorage(folder.root),
                { Instant.ofEpochSecond(1_800_000_000) },
            )
        val gym = store.addGym("North")!!
        plateSets.forEach { plateSet -> store.updateGym(gym.id) { it.savingPlateSet(plateSet) } }
        val exercise = store.saveExercise(Exercise(name = "Bench Press"))
        variant =
            store.saveVariant(
                Variant(
                    exerciseId = exercise.id,
                    gymAvailability = GymAvailability.allGyms,
                    equipment = "Barbell",
                    weightStep = 2.5,
                    baseWeight = 20.0,
                    plateLoading = PlateLoading.perSide,
                )
            )
        store.saveSession(
            WorkoutSession(
                gymId = gym.id,
                startedAt = store.now().minusSeconds(86_400),
                exercises =
                    listOf(
                        SessionExercise(
                            variant.id,
                            sets = listOf(WorkoutSet(SetType.working, weight = 85.0, reps = 9)),
                        )
                    ),
            )
        )
        val day =
            TrainingDay(
                name = "Upper",
                exercises = listOf(PlanExercise(exercise.id, sets = 2, repRange = RepRange(8, 12))),
            )
        store.createPlan("Sample", PlanVersion(createdAt = store.now(), days = listOf(day)))
        val manager =
            ActiveWorkoutSessionManager(
                compose.activity,
                store,
                ActiveWorkoutDraftStore(File(folder.root, "draft.json")),
            )
        compose.setContent {
            JustAnotherGymAppTheme {
                AppShell(store, AppPreferences(InMemoryPreferenceBackend()), manager)
            }
        }
        compose.onNodeWithText("Start Upper").performClick()
        compose.waitForIdle()
    }

    private fun assertShown(text: String) {
        compose.waitForIdle()
        compose.onNode(hasText(text, substring = true)).assertExists()
    }

    @Test
    fun aPlateSetCreatedDuringTheWorkoutIsAssignedAndUsedAtOnce() {
        startWorkout()

        compose.onNodeWithText("Set up plates for this gym").performClick()
        compose.onNodeWithText("New plate set").performClick()
        compose.onNodeWithText("Save").performClick()

        assertShown("25 + 5 + 2.5 kg per side")
        assertEquals(gym.plateSets.single(), gym.assignedPlateSet(variant.id))
    }

    @Test
    fun switchingThePlateSetRecalculatesAndNamesTheNearestWeight() {
        startWorkout(
            PlateSet(name = "Rack", plates = listOf(Plate(25.0), Plate(5.0), Plate(2.5))),
            PlateSet(name = "Heavy", plates = listOf(Plate(20.0), Plate(10.0))),
        )
        assertShown("25 + 5 + 2.5 kg per side")

        compose.onNode(hasText("Rack", substring = true)).performClick()
        compose.onNodeWithText("Heavy").performClick()

        assertShown("20 + 10 kg per side")
        assertShown("Nearest possible: 80 kg (−5 kg)")
        assertEquals("Heavy", gym.assignedPlateSet(variant.id)?.name)
    }
}
