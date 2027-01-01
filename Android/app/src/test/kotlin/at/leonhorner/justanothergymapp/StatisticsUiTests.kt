package at.leonhorner.justanothergymapp

import android.app.Application
import androidx.activity.ComponentActivity
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isSelectable
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performTextInput
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.ui.components.FullScreenHost
import at.leonhorner.justanothergymapp.ui.statistics.StatisticsScreen
import at.leonhorner.justanothergymapp.ui.statistics.sparklinePoints
import at.leonhorner.justanothergymapp.ui.theme.JustAnotherGymAppTheme
import java.time.Duration
import java.time.Instant
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** A plan with the days Push and Legs, and a deadlift that is not part of it. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "en-rUS-w393dp-h852dp-xhdpi")
class StatisticsUiTests {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @get:Rule val folder = TemporaryFolder()

    private val now = Instant.parse("2026-12-24T08:00:00Z")
    private lateinit var store: GymStore
    private lateinit var bench: Variant
    private lateinit var squat: Variant
    private lateinit var deadlift: Variant

    private fun variant(name: String, muscle: String): Variant =
        store.saveVariant(
            Variant(
                exerciseId =
                    store.saveExercise(Exercise(name = name, primaryMuscles = listOf(muscle))).id,
                equipment = "Barbell",
            )
        )

    private fun log(variant: Variant, weight: Double, daysAgo: Long, day: TrainingDay? = null) {
        store.saveSession(
            WorkoutSession(
                trainingDayId = day?.id,
                startedAt = now.minus(Duration.ofDays(daysAgo)),
                exercises =
                    listOf(
                        SessionExercise(
                            variantId = variant.id,
                            sets = listOf(WorkoutSet(SetType.working, weight, 1)),
                        )
                    ),
            )
        )
    }

    private fun day(name: String, vararg variants: Variant) =
        TrainingDay(
            name = name,
            exercises =
                variants.map {
                    PlanExercise(exerciseId = it.exerciseId, sets = 3, repRange = RepRange(1, 5))
                },
        )

    @Before
    fun openStatistics() {
        store = GymStore(GymLocalStorage(folder.root), LocalMediaStorage(folder.root), { now })
        bench = variant("Bench Press", "Chest")
        squat = variant("Squat", "Quads")
        deadlift = variant("Deadlift", "Back")
        val dips = variant("Dips", "Triceps")
        val push = day("Push", bench, dips)
        val legs = day("Legs", squat)
        store.createPlan(
            "Plan",
            PlanVersion(createdAt = now.minus(Duration.ofDays(60)), days = listOf(push, legs)),
        )
        log(squat, 100.0, daysAgo = 9, day = legs)
        log(bench, 80.0, daysAgo = 8, day = push)
        log(deadlift, 120.0, daysAgo = 4)
        log(bench, 85.0, daysAgo = 2, day = push)
        compose.setContent {
            JustAnotherGymAppTheme { FullScreenHost { StatisticsScreen(store) } }
        }
    }

    private fun scrollTo(text: String) {
        compose.onAllNodes(hasScrollToNodeAction()).onFirst().performScrollToNode(hasText(text))
    }

    @Test
    fun theDayTrainedLastIsShownFirstAndTheChipsSwitchIt() {
        compose.onNode(hasText("Push") and isSelectable()).assertIsSelected()
        compose.onNodeWithText("Bench Press").assertExists()
        compose.onNodeWithText("Barbell · 85 kg × 1").assertExists()
        compose.onNodeWithContentDescription("Est. 1RM +5 kg in 12 weeks").assertExists()
        compose.onNodeWithText("Not trained yet").assertExists()
        compose.onNodeWithText("Squat").assertDoesNotExist()

        compose.onNode(hasText("Legs") and isSelectable()).performClick()

        compose.onNodeWithText("Squat").assertExists()
        compose.onNodeWithText("Bench Press").assertDoesNotExist()
    }

    @Test
    fun anExerciseOutsideOfThePlanIsListedWithItsAge() {
        scrollTo("Recently trained")
        compose.onNodeWithText("Deadlift").assertExists()
        compose.onNodeWithText("Barbell · 4 days ago").assertExists()
    }

    @Test
    fun anExerciseCanBePinnedAndUnpinnedOnItsPage() {
        compose.onNodeWithText("Pinned").assertDoesNotExist()
        compose.onNodeWithText("Bench Press").performClick()
        compose.onNodeWithText("Bench Press · Barbell").assertExists()
        compose.onNodeWithText("+5 kg in 12 weeks").assertExists()
        compose.onNodeWithText("Personal records").assertExists()

        compose.onNodeWithContentDescription("Pin to statistics").performClick()
        assertEquals(listOf(bench.id), store.state.value.pinnedVariantIds)
        compose.onNodeWithContentDescription("Close").performClick()
        compose.onNodeWithText("Pinned").assertIsDisplayed()

        compose.onAllNodes(hasText("Bench Press")).onFirst().performClick()
        compose.onNodeWithContentDescription("Unpin from statistics").performClick()
        compose.onNodeWithContentDescription("Close").performClick()
        compose.onNodeWithText("Pinned").assertDoesNotExist()
    }

    @Test
    fun allExercisesCanBeSearchedAndOpened() {
        scrollTo("All exercises")
        compose.onNodeWithText("All exercises").performClick()
        compose.onNodeWithText("3 exercises").assertExists()

        compose.onNode(hasSetTextAction()).performTextInput("back")
        compose.onNodeWithText("1 exercise").assertExists()
        compose.onAllNodes(hasText("Deadlift")).onFirst().performClick()

        compose.onNodeWithText("Deadlift · Barbell").assertExists()
    }

    @Test
    fun theLineRunsFromLeftToRightWithTheHighestValueAtTheTop() {
        assertEquals(
            listOf(Offset(0f, 1f), Offset(0.5f, 0f), Offset(1f, 0.5f)),
            sparklinePoints(listOf(1.0, 3.0, 2.0)),
        )
        assertEquals(listOf(Offset(0f, 0.5f), Offset(1f, 0.5f)), sparklinePoints(listOf(4.0, 4.0)))
        assertEquals(listOf(Offset(1f, 0.5f)), sparklinePoints(listOf(4.0)))
        assertEquals(emptyList<Offset>(), sparklinePoints(emptyList()))
    }
}
