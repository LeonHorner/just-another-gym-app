package at.leonhorner.justanothergymapp

import android.app.Application
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.height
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
import at.leonhorner.justanothergymapp.ui.training.CALENDAR_DAY_TAG
import at.leonhorner.justanothergymapp.ui.training.CALENDAR_LIST_TAG
import java.io.File
import java.time.LocalDate
import java.time.ZoneId
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Opens the calendar from the home screen. Today is December 22, 2026. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "en-rUS-w393dp-h852dp-xhdpi")
class TrainingCalendarUiTests {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @get:Rule val folder = TemporaryFolder()

    /** The day also offers to log a weight. */
    private val inWorkouts =
        hasAnyAncestor(hasTestTag(CALENDAR_DAY_TAG)) and hasClickAction() and !hasText("Log weight")

    @Before
    fun openCalendar() {
        val now = noon(2026, 12, 22)
        val store = GymStore(GymLocalStorage(folder.root), LocalMediaStorage(folder.root), { now })
        // One workout on December 7, two on the 8th and four on the 9th.
        listOf(7 to 1, 8 to 2, 9 to 4).forEach { (day, count) ->
            repeat(count) { index ->
                store.saveSession(
                    WorkoutSession(
                        startedAt = noon(2026, 12, day).plusSeconds(3600L * index),
                        durationSeconds = 60 * (30 + index),
                    )
                )
            }
        }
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
        compose.onNodeWithText("This week").performClick()
        compose.waitForIdle()
    }

    private fun noon(year: Int, month: Int, day: Int) =
        LocalDate.of(year, month, day).atTime(12, 0).atZone(ZoneId.systemDefault()).toInstant()

    private fun day(name: String) = compose.onNodeWithContentDescription(name, substring = true)

    private fun selectDay(name: String): Dp {
        day(name).performClick()
        compose.waitForIdle()
        return compose.onNodeWithTag(CALENDAR_DAY_TAG).getUnclippedBoundsInRoot().height
    }

    @Test
    fun todayIsSelectedWhenTheCalendarOpens() {
        day("December 22, 2026").assertIsSelected()
        compose
            .onNode(hasAnyAncestor(hasTestTag(CALENDAR_DAY_TAG)) and hasText("Dec 22, 2026"))
            .assertIsDisplayed()
    }

    @Test
    fun todayIsNearTheMiddleOfTheCalendarWhenItOpens() {
        val list = compose.onNodeWithTag(CALENDAR_LIST_TAG).getUnclippedBoundsInRoot()
        val today = day("December 22, 2026").getUnclippedBoundsInRoot()

        val distance = (today.top + today.bottom) / 2 - (list.top + list.bottom) / 2
        assertTrue("$distance", distance > (-60).dp && distance < 60.dp)
    }

    @Test
    fun theNextMonthCanBeReached() {
        compose
            .onNodeWithTag(CALENDAR_LIST_TAG)
            .performScrollToNode(hasContentDescription("January 31, 2027", substring = true))

        day("January 31, 2027").assertIsDisplayed()
    }

    @Test
    fun theDayTakesOnlyTheHeightItsWorkoutsNeed() {
        val none = selectDay("December 10, 2026")
        compose.onNode(hasText("No workout")).assertIsDisplayed()
        val one = selectDay("December 7, 2026")
        val two = selectDay("December 8, 2026")
        val four = selectDay("December 9, 2026")

        assertTrue("$none", none < 112.dp)
        assertTrue("$none $one $two", none < one && one < two)
        assertEquals(two.value, four.value, 1f)
    }

    @Test
    fun allWorkoutsOfABusyDayCanBeReachedByScrolling() {
        selectDay("December 9, 2026")

        compose.onAllNodes(inWorkouts).assertCountEquals(4)
        compose
            .onNode(inWorkouts and hasText("12:00", substring = true))
            .performScrollTo()
            .assertIsDisplayed()
    }

    @Test
    fun theWorkoutsNeverCoverTheSelectedDay() {
        // December 8 moves to the bottom edge, where its workouts will appear.
        compose
            .onNodeWithTag(CALENDAR_LIST_TAG)
            .performScrollToNode(hasContentDescription("October 1, 2026", substring = true))
        compose
            .onNodeWithTag(CALENDAR_LIST_TAG)
            .performScrollToNode(hasContentDescription("December 8, 2026", substring = true))

        selectDay("December 8, 2026")

        val list = compose.onNodeWithTag(CALENDAR_LIST_TAG).getUnclippedBoundsInRoot()
        assertTrue(day("December 8, 2026").getUnclippedBoundsInRoot().bottom <= list.bottom + 1.dp)
    }

    @Test
    fun tappingTheSelectedDayAgainHidesItsWorkoutsAndTheCalendarFillsTheScreen() {
        selectDay("December 7, 2026")
        day("December 7, 2026").performClick()

        compose.onNodeWithTag(CALENDAR_DAY_TAG).assertDoesNotExist()
        val list = compose.onNodeWithTag(CALENDAR_LIST_TAG).getUnclippedBoundsInRoot()
        assertEquals(852f, list.bottom.value, 1f)
    }

    @Test
    fun closingAWorkoutReturnsToTheSameDayAndPosition() {
        selectDay("December 7, 2026")
        val position = day("December 7, 2026").getUnclippedBoundsInRoot().top
        compose.onNode(inWorkouts).performClick()
        compose.waitForIdle()
        compose.onNodeWithText("Training calendar").assertDoesNotExist()

        compose.onNodeWithContentDescription("Close").performClick()
        compose.waitForIdle()

        compose.onNodeWithText("Training calendar").assertIsDisplayed()
        day("December 7, 2026").assertIsSelected()
        assertEquals(position, day("December 7, 2026").getUnclippedBoundsInRoot().top)
    }
}
