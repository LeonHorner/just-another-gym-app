package at.leonhorner.justanothergymapp

import android.app.Application
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isDialog
import androidx.compose.ui.test.isPopup
import androidx.compose.ui.test.isSelectable
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.Gym
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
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
import java.util.UUID
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Switches the variant in a workout at "North", where the exercise has a cable. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "en-rUS-w393dp-h852dp-xhdpi")
class OtherGymVariantsUiTests {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @get:Rule val folder = TemporaryFolder()

    private lateinit var store: GymStore
    private lateinit var manager: ActiveWorkoutSessionManager
    private lateinit var south: Gym
    private lateinit var cable: Variant
    private lateinit var machine: Variant

    private val item
        get() = manager.activeController.value!!.state.value.exercises.last()

    private fun startWorkout(atGym: Boolean = true, machineGym: (north: Gym, south: Gym) -> Gym) {
        val now = Instant.ofEpochSecond(1_800_000_000)
        store = GymStore(GymLocalStorage(folder.root), LocalMediaStorage(folder.root), { now })
        val north = store.addGym("North", selectAsCurrent = atGym)!!
        south = store.addGym("South", selectAsCurrent = false)!!
        val bench = store.saveExercise(Exercise(name = "Bench"))
        cable = store.saveVariant(variant(bench.id, "Cable", north))
        machine = store.saveVariant(variant(bench.id, "Machine", machineGym(north, south)))
        val day =
            TrainingDay(
                name = "Upper",
                exercises = listOf(PlanExercise(bench.id, sets = 2, repRange = RepRange(8, 12))),
            )
        store.createPlan("Sample", PlanVersion(createdAt = store.now(), days = listOf(day)))
        manager =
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

    private fun variant(exerciseId: UUID, equipment: String, gym: Gym) =
        Variant(
            exerciseId = exerciseId,
            gymAvailability = GymAvailability.selectedGyms,
            gymIds = listOf(gym.id),
            equipment = equipment,
            weightKind = WeightKind.bodyweight,
        )

    /** The strip of exercises names the equipment too, but is selectable. */
    private fun openVariantMenu() {
        compose.onNode(hasText("Cable") and !isSelectable()).performClick()
    }

    private fun chooseMachineOfSouth() {
        openVariantMenu()
        compose.onNodeWithText("From other gyms").performClick()
        compose.onNode(hasText("South") and hasAnyAncestor(isDialog())).performClick()
        compose.waitForIdle()
    }

    private fun gymsOfMachine() =
        store.state.value.snapshot.variants.first { it.id == machine.id }.gymIds.toSet()

    @Test
    fun variantsOfOtherGymsAreOnlyBehindTheirOwnEntry() {
        startWorkout { _, south -> south }

        openVariantMenu()

        compose
            .onNode(hasText("Machine", substring = true) and hasAnyAncestor(isPopup()))
            .assertDoesNotExist()
        compose.onNodeWithText("From other gyms").assertExists()
    }

    @Test
    fun theEntryIsMissingWhenTheGymHasAllVariants() {
        startWorkout { north, _ -> north }

        openVariantMenu()

        compose.onNode(hasText("Machine") and hasAnyAncestor(isPopup())).assertExists()
        compose.onNodeWithText("From other gyms").assertDoesNotExist()
    }

    @Test
    fun withoutAGymTheMenuNamesTheGymsOfTheMachines() {
        startWorkout(atGym = false) { _, south -> south }

        openVariantMenu()

        listOf("Cable" to "North", "Machine" to "South").forEach { (equipment, gym) ->
            compose
                .onNode(hasText(equipment) and hasText(gym) and hasAnyAncestor(isPopup()))
                .assertExists()
        }
    }

    @Test
    fun choosingAVariantOfAnotherGymUsesItWithoutAssigningItYet() {
        startWorkout { _, south -> south }

        chooseMachineOfSouth()

        assertEquals(machine.id, item.variantId)
        assertEquals(setOf(south.id), gymsOfMachine())
    }

    @Test
    fun loggedSetsAreAskedAboutBeforeAnythingChanges() {
        startWorkout { _, south -> south }
        manager.activeController.value!!.toggleCheckOff(0, 0, store)
        compose.waitForIdle()

        chooseMachineOfSouth()

        assertEquals(cable.id, item.variantId)
        compose.onNodeWithText("Only the next sets").performClick()
        compose.waitForIdle()
        assertEquals(machine.id, item.variantId)
    }
}
