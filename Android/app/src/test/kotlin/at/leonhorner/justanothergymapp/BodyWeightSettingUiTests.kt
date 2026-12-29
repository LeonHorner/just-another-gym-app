package at.leonhorner.justanothergymapp

import android.app.Application
import androidx.activity.ComponentActivity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasAnyDescendant
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isToggleable
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performSemanticsAction
import at.leonhorner.justanothergymapp.core.health.HealthBodyWeight
import at.leonhorner.justanothergymapp.core.health.HealthWorkout
import at.leonhorner.justanothergymapp.core.model.BodyWeightEntry
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.data.AppPreferences
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.InMemoryPreferenceBackend
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.health.HealthAvailability
import at.leonhorner.justanothergymapp.health.HealthClient
import at.leonhorner.justanothergymapp.health.HealthFeature
import at.leonhorner.justanothergymapp.health.HealthSync
import at.leonhorner.justanothergymapp.training.ActiveWorkoutDraftStore
import at.leonhorner.justanothergymapp.training.ActiveWorkoutSessionManager
import at.leonhorner.justanothergymapp.ui.AppShell
import at.leonhorner.justanothergymapp.ui.theme.JustAnotherGymAppTheme
import at.leonhorner.justanothergymapp.ui.training.CALENDAR_DAY_TAG
import at.leonhorner.justanothergymapp.ui.training.CALENDAR_LEGEND_TAG
import java.io.File
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.UUID
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Body weights in the calendar and the switch that turns them off. Today is December 22, 2026. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "en-rUS-w393dp-h852dp-xhdpi")
class BodyWeightSettingUiTests {
    private class FakeClient : HealthClient {
        val weights = mutableSetOf<UUID>()

        override fun availability() = HealthAvailability.AVAILABLE

        override suspend fun allowedFeatures() = HealthFeature.entries.toSet()

        override suspend fun write(workout: HealthWorkout) = Unit

        override suspend fun deleteWorkout(sessionId: UUID) = Unit

        override suspend fun write(entry: BodyWeightEntry) {
            weights += entry.id
        }

        override suspend fun deleteBodyWeight(entryId: UUID) {
            weights -= entryId
        }

        override suspend fun bodyWeights(since: Instant) = emptyList<HealthBodyWeight>()
    }

    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @get:Rule val folder = TemporaryFolder()

    private val client = FakeClient()
    private lateinit var store: GymStore
    private lateinit var health: HealthSync

    @Before
    fun openApp() {
        val now = noon(22)
        store = GymStore(GymLocalStorage(folder.root), LocalMediaStorage(folder.root), { now })
        // The calendar is only offered after the first workout.
        store.saveSession(WorkoutSession(startedAt = noon(1), durationSeconds = 3600))
        health =
            HealthSync(
                store,
                client,
                InMemoryPreferenceBackend(),
                CoroutineScope(Dispatchers.Unconfined),
            ) {
                ""
            }
        val manager =
            ActiveWorkoutSessionManager(
                compose.activity,
                store,
                ActiveWorkoutDraftStore(File(folder.root, "draft.json")),
            )
        compose.setContent {
            JustAnotherGymAppTheme {
                AppShell(
                    store,
                    AppPreferences(InMemoryPreferenceBackend()),
                    manager,
                    health = health,
                )
            }
        }
    }

    private fun noon(day: Int): Instant =
        LocalDate.of(2026, 12, day).atTime(12, 0).atZone(ZoneId.systemDefault()).toInstant()

    /**
     * Touches do not reach the windows of sheets and dialogs in Robolectric, so buttons are
     * triggered directly.
     */
    private fun SemanticsNodeInteraction.tap() {
        performSemanticsAction(SemanticsActions.OnClick)
        compose.waitForIdle()
    }

    private fun tap(text: String) = compose.onNodeWithText(text).tap()

    private fun openHealthConnect() {
        compose
            .onNode(
                hasScrollToNodeAction() and hasAnyDescendant(hasText("Suggest weight and reps"))
            )
            .performScrollToNode(hasText("Health Connect"))
        tap("Health Connect")
    }

    private fun day(name: String) = compose.onNodeWithContentDescription(name, substring = true)

    private val switch
        get() = compose.onNode(isToggleable() and hasText("Track body weight"))

    @Test
    fun aWeightCanBeAddedAndDeletedInTheCalendar() {
        store.saveBodyWeight(BodyWeightEntry(measuredAt = noon(7), weight = 79.6))
        tap("This week")
        day("December 9, 2026").tap()
        tap("Log weight")
        tap("Save")
        assertEquals(
            listOf(noon(7), noon(9)),
            store.state.value.snapshot.bodyWeights.map { it.measuredAt },
        )

        day("December 9, 2026, rest day, Body weight").assertExists()
        compose.onNode(hasAnyAncestor(hasTestTag(CALENDAR_DAY_TAG)) and hasText("79.6 kg")).tap()
        tap("Delete entry")
        tap("Delete")
        assertEquals(listOf(noon(7)), store.state.value.snapshot.bodyWeights.map { it.measuredAt })

        day("December 23, 2026").tap()
        compose.onNodeWithText("Log weight").assertDoesNotExist()
    }

    @Test
    fun theCalendarExplainsItsDotsOnlyWhileBodyWeightsAreShown() {
        tap("This week")
        compose.onNodeWithTag(CALENDAR_LEGEND_TAG).assertExists()
        compose.onNodeWithContentDescription("Close").tap()

        tap("More")
        switch.tap()
        // The settings also have a section with this name.
        compose.onNode(hasText("Training") and hasClickAction()).tap()
        tap("This week")
        compose.onNodeWithTag(CALENDAR_LEGEND_TAG).assertDoesNotExist()
    }

    @Test
    fun withoutEntriesTheSwitchHidesTheBodyWeightRightAway() {
        tap("More")
        switch.assertIsOn().tap()
        switch.assertIsOff()

        tap("Statistics")
        compose.onNodeWithText("Log weight").assertDoesNotExist()
    }

    @Test
    fun keptEntriesAreBackAfterTurningItOnAgain() {
        store.saveBodyWeight(BodyWeightEntry(measuredAt = noon(7), weight = 79.6))
        tap("More")
        switch.tap()
        compose.onNodeWithText("Delete, also in Health Connect").assertDoesNotExist()
        tap("Cancel")
        switch.assertIsOn().tap()
        tap("Keep entries")
        switch.assertIsOff()
        tap("Statistics")
        compose.onNodeWithText("79.6 kg").assertDoesNotExist()

        tap("More")
        switch.tap()
        tap("Statistics")
        compose.onNodeWithText("79.6 kg").assertExists()
    }

    @Test
    fun entriesCanAlsoBeDeletedInHealthConnect() {
        health.turnOn(HealthFeature.WRITE_BODY_WEIGHT)
        store.saveBodyWeight(BodyWeightEntry(measuredAt = noon(7), weight = 79.6))
        assertEquals(1, client.weights.size)

        tap("More")
        switch.tap()
        compose.onNodeWithText("Delete entries").assertExists()
        tap("Delete, also in Health Connect")
        switch.assertIsOff()
        assertEquals(0, client.weights.size)
        assertEquals(0, store.state.value.snapshot.bodyWeights.size)
    }

    @Test
    fun turningOffAHealthSwitchAsksAndTheBodyWeightSwitchAsksAgain() {
        health.turnOn(HealthFeature.WRITE_BODY_WEIGHT)
        tap("More")
        openHealthConnect()
        val writing = compose.onNode(isToggleable() and hasText("Write body weight"))
        store.saveBodyWeight(BodyWeightEntry(measuredAt = noon(7), weight = 79.6))
        writing.assertIsOn().tap()
        tap("Cancel")
        writing.assertIsOn().tap()
        tap("Keep in Health Connect")
        writing.assertIsOff()
        assertEquals(1, client.weights.size)

        compose.onNodeWithContentDescription("Close").tap()
        store.deleteAllBodyWeights()
        switch.tap()
        compose.onNodeWithText("Delete entries").assertDoesNotExist()
        tap("Delete from Health Connect")
        switch.assertIsOff()
        assertEquals(0, client.weights.size)
    }

    @Test
    fun recordsCanBeDeletedWhenAHealthSwitchIsTurnedOff() {
        health.turnOn(HealthFeature.WRITE_BODY_WEIGHT)
        store.saveBodyWeight(BodyWeightEntry(measuredAt = noon(7), weight = 79.6))
        tap("More")
        openHealthConnect()
        compose.onNode(isToggleable() and hasText("Write body weight")).tap()
        tap("Delete from Health Connect")
        assertEquals(0, client.weights.size)
        assertEquals(1, store.state.value.snapshot.bodyWeights.size)
    }
}
