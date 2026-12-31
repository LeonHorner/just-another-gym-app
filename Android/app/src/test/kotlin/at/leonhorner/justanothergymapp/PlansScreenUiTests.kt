package at.leonhorner.justanothergymapp

import android.app.Application
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isSelectable
import androidx.compose.ui.test.isSelected
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextReplacement
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.data.AppPreferences
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.InMemoryPreferenceBackend
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.training.ActiveWorkoutDraftStore
import at.leonhorner.justanothergymapp.training.ActiveWorkoutSessionManager
import at.leonhorner.justanothergymapp.training.PendingWorkoutStart
import at.leonhorner.justanothergymapp.ui.AppShell
import at.leonhorner.justanothergymapp.ui.theme.JustAnotherGymAppTheme
import java.io.File
import java.time.Instant
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Opens the plan "Winter" from the list of all plans while "Summer" is active. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "en-rUS-w393dp-h852dp-xhdpi")
class PlansScreenUiTests {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @get:Rule val folder = TemporaryFolder()

    private lateinit var store: GymStore
    private lateinit var summer: Plan
    private lateinit var winter: Plan
    private lateinit var manager: ActiveWorkoutSessionManager

    private val state
        get() = store.state.value

    @Before
    fun showInactivePlan() {
        store =
            GymStore(
                GymLocalStorage(folder.root),
                LocalMediaStorage(folder.root),
                { Instant.ofEpochSecond(1_800_000_000) },
            )
        summer = store.createPlan("Summer", version("Beach day"))
        winter = store.createPlan("Winter", version("Snow day"))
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
        compose.onNodeWithText("Plans").performClick()
        compose.onNodeWithText("All plans").performClick()
        compose.onNode(hasText("Winter") and hasClickAction()).performClick()
        compose.waitForIdle()
    }

    private fun version(day: String) =
        PlanVersion(createdAt = store.now(), days = listOf(TrainingDay(name = day)))

    @Test
    fun showingAPlanDoesNotActivateIt() {
        compose.onNodeWithText("Snow day").assertExists()

        assertEquals(summer.id, state.activePlanId)
    }

    @Test
    fun theButtonActivatesTheShownPlan() {
        compose.onNodeWithText("Use as active plan").performClick()

        assertEquals(winter.id, state.activePlanId)
        compose.onNodeWithText("Snow day").assertExists()
        compose.onAllNodesWithText("Use as active plan").assertCountEquals(0)
    }

    @Test
    fun savingTheShownPlanLeavesTheOtherOneActive() {
        compose.onNodeWithContentDescription("More plan actions").performClick()
        compose.onNodeWithText("Edit plan").performClick()
        compose.onNodeWithText("Name, reason for change, duration").performClick()
        compose.onNode(hasSetTextAction() and hasText("Winter")).performTextReplacement("Cold")
        compose.onNodeWithText("Save").performClick()

        assertEquals(listOf("Summer", "Cold"), state.snapshot.plans.map { it.name })
        assertEquals(summer.id, state.activePlanId)
    }

    @Test
    fun onlyTheCardInThePlansTabHasAPencil() {
        compose.onAllNodesWithContentDescription("Edit plan").assertCountEquals(0)

        closeAllPlans()

        compose.onNodeWithContentDescription("Edit plan").assertExists()
    }

    @Test
    fun deletingTheShownPlanGoesBackToTheActiveOne() {
        compose.onNodeWithContentDescription("More plan actions").performClick()
        compose.onNodeWithText("Delete plan").performClick()
        compose.onNodeWithText("Delete").performClick()

        assertEquals(listOf(summer.id), state.snapshot.plans.map { it.id })
        assertEquals(summer.id, state.activePlanId)
        compose.onAllNodesWithText("Snow day").assertCountEquals(0)
    }

    @Test
    fun theArrowsInTheCardSwitchTheActivePlan() {
        closeAllPlans()

        compose.onNodeWithContentDescription("Switch active plan").performClick()
        compose.onNodeWithText("Winter").performClick()

        assertEquals(winter.id, state.activePlanId)
        compose.onNodeWithText("Snow day").assertExists()
        compose.onAllNodesWithText("Beach day").assertCountEquals(0)
    }

    @Test
    fun aSinglePlanHasNothingToSwitchTo() {
        store.deletePlan(winter.id)
        closeAllPlans()

        compose.onNodeWithText("Beach day").assertExists()
        compose.onAllNodesWithContentDescription("Switch active plan").assertCountEquals(0)
    }

    @Test
    fun theNextDayIsOpenAndOthersOpenBesideIt() {
        showTwoDayPlan()

        compose.onNodeWithText("1. Press").assertExists()
        compose.onNodeWithText("1. Row").assertDoesNotExist()

        compose.onNodeWithText("Pull").performClick()

        compose.onNodeWithText("1. Press").assertExists()
        compose.onNodeWithText("1. Row").assertExists()

        compose.onNodeWithText("Push").performClick()

        compose.onNodeWithText("1. Press").assertDoesNotExist()
        compose.onNodeWithText("1. Row").assertExists()
    }

    @Test
    fun aClosedDayShowsItsExercisesAndSets() {
        showTwoDayPlan()

        compose.onNodeWithText("1 exercise · 4 sets").assertExists()
    }

    @Test
    fun theDayOfTheRunningWorkoutIsMarkedAndOpen() {
        val version = showTwoDayPlan()
        compose.onNodeWithText("Next").assertExists()

        manager.requestStart(PendingWorkoutStart.PlanDay(version.id, version.days[1], null))
        compose.waitForIdle()
        manager.minimizeWorkout()
        compose.waitForIdle()

        compose.onNodeWithText("In progress").assertExists()
        compose.onNodeWithText("1. Row").assertExists()
        compose.onNodeWithText("1. Press").assertDoesNotExist()
    }

    @Test
    fun theVersionHistoryIsInTheMenuAndShowsTheChanges() {
        val version = showTwoDayPlan()
        val push = version.days[0]
        store.appendPlanVersion(
            PlanVersion(
                createdAt = store.now().plusSeconds(60),
                days = listOf(push.copy(exercises = push.exercises.map { it.copy(sets = 5) })),
            ),
            state.activePlan!!.id,
        )
        compose.waitForIdle()

        compose.onNodeWithContentDescription("More plan actions").performClick()
        compose.onNodeWithText("Version history (2)").performClick()

        compose.onNodeWithContentDescription("Changed, Press, Sets: 3 changes to 5").assertExists()
        compose.onNodeWithContentDescription("Removed, Pull, 1 exercise · 4 sets").assertExists()
        compose.onNodeWithContentDescription("Initial version").assertExists()
    }

    @Test
    fun theEditorManagesClosedDays() {
        showTwoDayPlan()
        compose.onNodeWithContentDescription("Edit plan").performClick()
        compose.onNodeWithText("1. Press").assertDoesNotExist()

        compose.onNodeWithContentDescription("Actions, Pull").performClick()
        // The dialog itself is not opened: Robolectric never becomes idle with a field in it.
        compose.onNodeWithText("Rename").assertExists()
        compose.onNodeWithText("Move up").performClick()
        compose.onNodeWithContentDescription("Actions, Push").performClick()
        compose.onNodeWithText("Delete").performClick()
        compose.onNodeWithText("Save").performClick()

        // The clock of the test stands still, so both versions have the same date.
        assertEquals(
            listOf("Pull"),
            state.activePlan?.versions?.last()?.days?.map { it.name },
        )
    }

    @Test
    fun anExerciseWithAnInvalidRangeCannotBeClosed() {
        showTwoDayPlan()
        compose.onNodeWithContentDescription("Edit plan").performClick()
        compose.onNodeWithText("Push").performClick()
        compose.onNodeWithText("1. Press").performClick()
        compose.onNode(hasSetTextAction() and hasText("Min reps")).performTextReplacement("")

        compose.onNodeWithText("1. Press").performClick()
        compose.onNodeWithText("Push").performClick()

        compose.onNode(hasSetTextAction() and hasText("Min reps")).assertExists()
    }

    @Test
    fun withoutMuscleGroupsThereIsNoOverview() {
        showTwoDayPlan()

        compose.onAllNodesWithText("Muscles").assertCountEquals(0)
    }

    @Test
    fun theMusclesOfAnOpenDayLeadToThoseOfThePlan() {
        showTwoDayPlan(pressMuscles = listOf("Chest"), pressSecondaryMuscles = listOf("Triceps"))
        compose.onNodeWithText("2 of 16 muscle groups").assertExists()

        // The next day is open and names its primary muscles.
        compose.onNode(hasText("Chest") and hasClickAction()).performClick()

        compose.onNode(hasText("Push") and isSelected()).assertExists()
        compose.onNode(hasText("Chest") and hasText("3 sets")).assertExists()
        compose.onNode(hasText("Triceps") and hasText("1.5 sets")).assertExists()
        compose.onNodeWithText("Not in the plan", substring = true).assertDoesNotExist()

        compose.onNodeWithText("Whole plan").performClick()

        compose.onNodeWithText("Not in the plan: Back, Biceps", substring = true).assertExists()
    }

    @Test
    fun theEditorShowsTheMusclesOfTheUnsavedPlan() {
        showTwoDayPlan(pressMuscles = listOf("Chest"))
        compose.onNodeWithContentDescription("Edit plan").performClick()
        compose.onNodeWithText("Push").performClick()
        compose.onNodeWithText("1. Press").performClick()
        compose.onNodeWithContentDescription("More sets").performClick()
        // An incomplete range blocks saving, but not the overview.
        compose.onNode(hasSetTextAction() and hasText("Min reps")).performTextReplacement("")

        compose.onNode(hasText("Chest") and hasClickAction()).performClick()

        compose.onNode(hasText("Push") and isSelected()).assertExists()
        compose.onNode(hasText("Chest") and hasText("4 sets")).assertExists()

        compose.onAllNodesWithContentDescription("Close").onLast().performClick()
        compose.onNode(hasSetTextAction() and hasText("Min reps")).assertExists()
    }

    @Test
    fun aDayWithoutMuscleGroupsSaysSo() {
        showTwoDayPlan(pressMuscles = listOf("Chest"))
        compose.onNodeWithText("1 of 16 muscle groups").performClick()

        compose.onNode(hasText("Pull") and isSelectable()).performClick()

        compose.onNodeWithText("No muscle groups are stored for these exercises.").assertExists()
    }

    /** The active plan with Push (Press, 3 sets) and Pull (Row, 4 sets) in the plans tab. */
    private fun showTwoDayPlan(
        pressMuscles: List<String> = emptyList(),
        pressSecondaryMuscles: List<String> = emptyList(),
    ): PlanVersion {
        fun day(name: String, exercise: Exercise, sets: Int) =
            TrainingDay(
                name = name,
                exercises =
                    listOf(
                        PlanExercise(
                            store.saveExercise(exercise).id,
                            sets,
                            RepRange.HYPERTROPHY,
                        )
                    ),
            )
        val version =
            PlanVersion(
                createdAt = store.now(),
                days =
                    listOf(
                        day(
                            "Push",
                            Exercise(
                                name = "Press",
                                primaryMuscles = pressMuscles,
                                secondaryMuscles = pressSecondaryMuscles,
                            ),
                            3,
                        ),
                        day("Pull", Exercise(name = "Row"), 4),
                    ),
            )
        store.setActivePlan(store.createPlan("Split", version).id)
        closeAllPlans()
        return version
    }

    /** Back to the plans tab, where the card of the active plan is. */
    private fun closeAllPlans() {
        while (
            compose.onAllNodesWithContentDescription("Close").fetchSemanticsNodes().isNotEmpty()
        ) {
            compose.onAllNodesWithContentDescription("Close").onLast().performClick()
            compose.waitForIdle()
        }
    }
}
