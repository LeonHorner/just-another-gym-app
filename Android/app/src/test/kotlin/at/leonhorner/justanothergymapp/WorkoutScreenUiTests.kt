package at.leonhorner.justanothergymapp

import android.app.Application
import androidx.activity.ComponentActivity
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.assertHasClickAction
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.click
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isDialog
import androidx.compose.ui.test.isSelectable
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import at.leonhorner.justanothergymapp.core.model.BodyWeightEntry
import at.leonhorner.justanothergymapp.core.model.Exercise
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
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * Drives the running workout through the whole app. The day is Bench, a superset of Row and Curl,
 * then Squat.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "en-rUS-w393dp-h852dp-xhdpi")
class WorkoutScreenUiTests {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @get:Rule val folder = TemporaryFolder()

    private var clock = Instant.ofEpochSecond(1_800_000_000)
    private lateinit var store: GymStore
    private lateinit var manager: ActiveWorkoutSessionManager
    private lateinit var draftStore: ActiveWorkoutDraftStore

    private val workout
        get() = manager.activeController.value!!.state.value

    private val order
        get() = workout.exercises.map { item -> names.getValue(item.exerciseId) }

    private lateinit var names: Map<java.util.UUID, String>

    @Before
    fun startWorkout() {
        store = GymStore(GymLocalStorage(folder.root), LocalMediaStorage(folder.root), { clock })
        val exercises =
            listOf("Bench", "Row", "Curl", "Squat").map { store.saveExercise(Exercise(name = it)) }
        names = exercises.associate { it.id to it.name }
        exercises.forEach {
            store.saveVariant(
                Variant(exerciseId = it.id, equipment = "None", weightKind = WeightKind.bodyweight)
            )
        }
        val day =
            TrainingDay(
                name = "Upper",
                exercises =
                    exercises.map {
                        PlanExercise(
                            it.id,
                            sets = 2,
                            repRange = RepRange(8, 12),
                            supersetGroup = if (it.name in setOf("Row", "Curl")) 1 else null,
                        )
                    },
            )
        store.createPlan("Sample", PlanVersion(createdAt = store.now(), days = listOf(day)))
        draftStore = ActiveWorkoutDraftStore(File(folder.root, "draft.json"))
        manager = ActiveWorkoutSessionManager(compose.activity, store, draftStore)
        compose.setContent {
            JustAnotherGymAppTheme {
                AppShell(store, AppPreferences(InMemoryPreferenceBackend()), manager)
            }
        }
        compose.onNodeWithText("Start Upper").performClick()
        compose.waitForIdle()
    }

    private fun pill(name: String): SemanticsNodeInteraction =
        compose.onNode(isSelectable() and hasText(name, substring = true))

    private fun assertOpen(name: String) {
        compose.waitForIdle()
        assertEquals(name, order[workout.selectedExerciseIndex])
        pill(name).assertIsSelected()
    }

    @Test
    fun tappingADistantExerciseOpensIt() {
        pill("Squat").performScrollTo().performClick()

        assertOpen("Squat")
    }

    @Test
    fun checkingOffASetSelectsTheNextOne() {
        compose.onNode(hasText("Check off set 1", substring = true)).performClick()
        compose.waitForIdle()

        assertEquals(1, workout.completedWorkingSetCount)
        compose.onNode(hasText("Check off set 2", substring = true)).assertExists()
    }

    @Test
    fun aScreenReaderHearsWhichSetAValueBelongsTo() {
        manager.activeController.value!!.addWarmUpSet(0, store)
        compose.waitForIdle()

        listOf(
                "Warm-up 1, Log set",
                "Set 1, Reps: 8",
                "Set 1, Complete previous set first",
                "Set 2, Reps: 8",
            )
            .forEach { compose.onNodeWithContentDescription(it).assertExists() }
    }

    @Test
    fun aSetAddedAfterTheLastOneIsNext() {
        val controller = manager.activeController.value!!
        repeat(2) { controller.toggleCheckOff(0, it, store) }
        compose.waitForIdle()

        controller.addWorkingSet(0, store)
        compose.waitForIdle()

        compose.onNode(hasText("Check off set 3", substring = true)).assertExists()
    }

    @Test
    fun setsAreAddedAndRemovedBelowTheList() {
        compose.onNodeWithContentDescription("Add set").performScrollTo().performClick()
        compose.waitForIdle()
        assertEquals(3, workout.exercises[0].sets.size)

        repeat(3) {
            compose
                .onNodeWithContentDescription("Delete last open set")
                .performScrollTo()
                .performClick()
            compose.waitForIdle()
        }

        assertEquals(0, workout.exercises[0].sets.size)
        compose.onNodeWithContentDescription("Delete last open set").assertIsNotEnabled()
    }

    @Test
    fun aSingleSetIsDeletedInItsInput() {
        val second = workout.exercises[0].sets[1].id
        compose.onNodeWithContentDescription("Set 1, Reps: 8").performScrollTo().performClick()
        compose.onNodeWithContentDescription("Delete set").performClick()
        compose.waitForIdle()

        assertEquals(listOf(second), workout.exercises[0].sets.map { it.id })
        compose.onNodeWithText("Set deleted").assertExists()
    }

    private fun useEquipment(equipment: String, settings: String = "") {
        val variant =
            store.state.value.snapshot.variants.first {
                it.exerciseId == workout.exercises[0].exerciseId
            }
        store.saveVariant(variant.copy(equipment = equipment, settings = settings))
        compose.waitForIdle()
    }

    @Test
    fun machinesOfferToAddSettingsAndShowTheSavedOnes() {
        useEquipment("Machine")
        compose.onNodeWithText("Add machine setting").assertHasClickAction()

        store.saveSettings(workout.exercises[0].variantId!!, " Seat 7 ")
        compose.waitForIdle()

        compose.onNodeWithText("Seat 7").assertHasClickAction()
        compose.onNodeWithText("Add machine setting").assertDoesNotExist()
    }

    @Test
    fun freeWeightsShowMachineSettingsOnlyWhenThereAreSome() {
        useEquipment("Dumbbell")
        compose.onNodeWithText("Add machine setting").assertDoesNotExist()

        useEquipment("Dumbbell", settings = "Bench 26°")
        compose.onNodeWithText("Bench 26°").assertExists()
    }

    private fun chooseAction(name: String) {
        compose.onNodeWithContentDescription("Exercise actions").performClick()
        compose.onNodeWithText(name).performClick()
        compose.waitForIdle()
    }

    private fun closeDetails() {
        compose.onNodeWithContentDescription("Edit variant").assertExists()
        compose.onNodeWithContentDescription("Close").performClick()
        compose.waitForIdle()
        compose.onNodeWithContentDescription("Edit variant").assertDoesNotExist()
    }

    @Test
    fun aTapOnTheExerciseCardOpensTheDetails() {
        val card = compose.onNode(hasText("Bench") and hasClickAction() and isSelectable().not())

        card.performTouchInput { click(centerLeft + Offset(4f, 0f)) }
        compose.waitForIdle()
        closeDetails()

        card.performTouchInput { click(bottomCenter - Offset(0f, 4f)) }
        compose.waitForIdle()
        closeDetails()
    }

    @Test
    fun theActionsOfTheExerciseIncludeDetailsAndSuperset() {
        chooseAction("Details")
        closeDetails()

        chooseAction("Superset")
        compose.onNode(hasText("2A. Row") and hasAnyAncestor(isDialog())).performClick()
        compose.waitForIdle()

        val groups = workout.exercises.associate { names[it.exerciseId] to it.supersetGroup }
        assertNotNull(groups["Bench"])
        assertEquals(groups["Bench"], groups["Row"])
        compose.onNodeWithContentDescription("Edit variant").assertDoesNotExist()
    }

    @Test
    fun theOverviewMovesOnlyOneExercise() {
        compose.onNodeWithContentDescription("Exercise overview").performClick()
        compose.onAllNodesWithContentDescription("Move up")[1].performClick()
        compose.waitForIdle()

        assertEquals(listOf("Row", "Bench", "Curl", "Squat"), order)
        assertEquals(listOf(null, null, null, null), workout.exercises.map { it.supersetGroup })
    }

    @Test
    fun aFinishedWorkoutOffersToUpdateThePlanWithItsChanges() {
        val controller = manager.activeController.value!!
        repeat(2) { controller.toggleCheckOff(0, it, store) }
        controller.addWorkingSet(0, store)
        controller.removeExercise(3)
        clock = clock.plusSeconds(3600)
        manager.finishWorkout()

        compose.onNodeWithText("Update plan").performScrollTo().performClick()
        compose
            .onNodeWithText("• Bench: 3 instead of 2 sets\n• Squat removed", substring = true)
            .assertExists()
        compose.onNode(hasText("Update plan") and hasAnyAncestor(isDialog())).performClick()
        compose.waitForIdle()

        compose.onNodeWithText("Plan updated").assertExists()
        val plan = store.state.value.snapshot.plans.single()
        assertEquals(listOf(3, 2, 2), plan.latestVersion!!.days.single().exercises.map { it.sets })
        assertEquals(2, plan.versions.size)
    }

    @Test
    fun aWorkoutThatCannotBeStoredStaysActiveWithItsDraft() {
        manager.activeController.value!!.toggleCheckOff(0, 0, store)
        blockStorage()

        manager.finishWorkout()
        compose.waitForIdle()

        assertEquals(1, manager.activeController.value?.state?.value?.completedWorkingSetCount)
        assertEquals(workout.sessionId, draftStore.load()?.sessionId)
        assertNull(manager.completedWorkout.value)
        compose.onNodeWithText("Something went wrong").assertExists()
    }

    @Test
    fun finishingAgainStoresTheWorkoutOnceTheStorageWorks() {
        manager.activeController.value!!.toggleCheckOff(0, 0, store)
        val sessionId = workout.sessionId
        val blocker = blockStorage()
        manager.finishWorkout()

        blocker.deleteRecursively()
        manager.finishWorkout()
        compose.waitForIdle()

        assertEquals(listOf(sessionId), store.state.value.snapshot.sessions.map { it.id })
        assertNull(manager.activeController.value)
        assertNull(draftStore.load())
        compose.onNodeWithText("Workout complete").assertExists()
    }

    /** Makes storing fail until the returned directory, which is in the way, is deleted. */
    private fun blockStorage(): File =
        File(folder.root, "gym-data-v1.json.tmp").also { File(it, "blocker").mkdirs() }

    @Test
    fun cancellingLeavesThePlanUntouched() {
        val controller = manager.activeController.value!!
        controller.toggleCheckOff(0, 0, store)
        controller.addWorkingSet(0, store)
        clock = clock.plusSeconds(3600)
        manager.finishWorkout()

        compose.onNodeWithText("Update plan").performScrollTo().performClick()
        compose.onNodeWithText("Cancel").performClick()
        compose.waitForIdle()

        compose.onNodeWithText("Update plan").assertExists()
        assertEquals(1, store.state.value.snapshot.plans.single().versions.size)
    }

    @Test
    fun aWorkoutThatFollowedThePlanOffersNoUpdate() {
        manager.activeController.value!!.toggleCheckOff(0, 0, store)
        clock = clock.plusSeconds(3600)
        manager.finishWorkout()
        compose.waitForIdle()

        compose.onNodeWithText("Workout complete").assertExists()
        compose.onNodeWithText("Update plan").assertDoesNotExist()
    }

    @Test
    fun theSummaryEstimatesCaloriesAndNamesAnOldBodyWeight() {
        manager.activeController.value!!.toggleCheckOff(0, 0, store)
        clock = clock.plusSeconds(3600)
        manager.finishWorkout()
        compose.waitForIdle()
        compose.onNodeWithText("Log your weight to estimate calories").assertExists()

        store.saveBodyWeight(
            BodyWeightEntry(measuredAt = clock.minusSeconds(40L * 86_400), weight = 80.0)
        )
        compose.waitForIdle()
        compose.onNodeWithText("About 13 kcal, estimated").assertExists()

        compose.onNodeWithText("Estimated with 80 kg from", substring = true).performClick()
        compose.onNodeWithText("Save").performSemanticsAction(SemanticsActions.OnClick)
        compose.waitForIdle()
        compose.onNodeWithText("About 13 kcal, estimated").assertExists()
        compose.onNodeWithText("Estimated with", substring = true).assertDoesNotExist()
    }
}
