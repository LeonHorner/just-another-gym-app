package at.leonhorner.justanothergymapp

import android.app.Application
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performTextInput
import at.leonhorner.justanothergymapp.core.model.PlannedWorkout
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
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
import java.time.LocalDate
import java.time.ZoneId
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Plans single workouts and starts them, without a training plan. Today is December 22, 2026. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "en-rUS-w393dp-h852dp-xhdpi")
class PlannedWorkoutUiTests {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @get:Rule val folder = TemporaryFolder()

    private val today = LocalDate.of(2026, 12, 22)
    private val now = today.atTime(12, 0).atZone(ZoneId.systemDefault()).toInstant()
    private val hotel = PlannedWorkout(name = "Hotel", day = today, createdAt = now)
    private lateinit var store: GymStore
    private lateinit var manager: ActiveWorkoutSessionManager

    private val planned
        get() = store.state.value.snapshot.plannedWorkouts

    private val runningTitle
        get() = manager.activeController.value?.state?.value?.title

    private fun open(vararg workouts: PlannedWorkout) {
        store = GymStore(GymLocalStorage(folder.root), LocalMediaStorage(folder.root), { now })
        // Without any data, the home screen shows its welcome.
        store.saveSession(WorkoutSession(startedAt = now.minusSeconds(86_400)))
        workouts.forEach(store::savePlannedWorkout)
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
        compose.waitForIdle()
    }

    private fun tap(text: String) {
        compose.onNode(hasText(text) and hasClickAction()).performClick()
        compose.waitForIdle()
    }

    private fun tapIcon(description: String) {
        compose.onNodeWithContentDescription(description).performClick()
        compose.waitForIdle()
    }

    private fun scrollHomeTo(text: String) {
        compose.onAllNodes(hasScrollToNodeAction()).onFirst().performScrollToNode(hasText(text))
    }

    private fun openSingleWorkouts() {
        tap("Plans")
        tap("Single workouts")
    }

    @Test
    fun theHomeScreenHasNoSectionWhileNothingIsPlanned() {
        open(hotel.copy(completedAt = now))

        compose.onAllNodesWithText("Planned").assertCountEquals(0)
        compose.onAllNodesWithContentDescription("Plan workout").assertCountEquals(0)
    }

    @Test
    fun thePlusNextToThePlannedWorkoutsOnTheHomeScreenPlansAnotherOne() {
        open(hotel)
        scrollHomeTo("Hotel")
        compose.onNodeWithText("Today · 0 exercises").assertExists()

        tapIcon("Plan workout")
        compose.onNodeWithText("Save").assertIsNotEnabled()
        compose.onNode(hasSetTextAction() and hasText("Name")).performTextInput("Park")
        tap("Save")

        assertEquals(listOf("Hotel", "Park"), planned.map { it.name })
        assertNull(planned.last().day)
    }

    @Test
    fun aPlannedWorkoutStartsFromTheHomeScreenAndIsThenMarkedAsRunning() {
        open(hotel)
        scrollHomeTo("Hotel")

        tapIcon("Start Hotel")
        assertEquals("Hotel", runningTitle)

        manager.minimizeWorkout()
        compose.waitForIdle()
        compose.onNodeWithText("In progress").assertExists()
        compose.onAllNodesWithContentDescription("Start Hotel").assertCountEquals(0)
    }

    @Test
    fun aPlannedWorkoutStartsFromTheCalendar() {
        open(hotel)
        tap("This week")

        compose.onNodeWithContentDescription("December 22, 2026", substring = true).assertExists()
        compose.onAllNodesWithText("1 planned").assertCountEquals(1)
        // The same button is on the home screen below the calendar.
        compose.onAllNodesWithContentDescription("Start Hotel").onLast().performClick()
        compose.waitForIdle()
        assertEquals("Hotel", runningTitle)
    }

    @Test
    fun theDayOfTheCalendarIsUsedForANewWorkout() {
        open()
        tap("This week")
        tap("Plan workout")
        compose.onNode(hasSetTextAction() and hasText("Name")).performTextInput("Park")
        tap("Save")

        assertEquals(listOf(today), planned.map { it.day })
    }

    @Test
    fun singleWorkoutsAreSortedIntoSectionsAndCanBePlannedAgain() {
        open(
            hotel,
            PlannedWorkout(name = "Park", createdAt = now),
            PlannedWorkout(name = "Beach", createdAt = now, completedAt = now),
        )
        openSingleWorkouts()
        listOf("With a date", "Without a date", "Completed", "Completed on Dec 22, 2026").forEach {
            compose.onNodeWithText(it).assertExists()
        }

        tapIcon("Plan again, Beach")
        tap("Save")

        assertEquals(listOf("Hotel", "Park", "Beach", "Beach"), planned.map { it.name })
        assertEquals(1, planned.count { it.isCompleted })
    }

    @Test
    fun aPlannedWorkoutLosesItsDateAndIsDeletedAfterAQuestion() {
        open(hotel)
        openSingleWorkouts()
        tap("Hotel")
        tapIcon("Edit workout")
        tap("Date")
        tap("Save")
        assertEquals(listOf(hotel.copy(day = null)), planned)

        tapIcon("Actions, Hotel")
        tap("Delete workout")
        assertEquals(1, planned.size)
        tap("Delete")

        assertTrue(planned.isEmpty())
        compose.onNodeWithText("Nothing planned yet").assertExists()
    }

    @Test
    fun startingFromThePageShowsTheWorkout() {
        open(hotel)
        openSingleWorkouts()
        tap("Hotel")
        compose.onNodeWithText("Your training cycle stays unchanged.").assertExists()

        tap("Start now")

        assertEquals("Hotel", runningTitle)
        compose.onAllNodesWithText("Your training cycle stays unchanged.").assertCountEquals(0)
    }
}
