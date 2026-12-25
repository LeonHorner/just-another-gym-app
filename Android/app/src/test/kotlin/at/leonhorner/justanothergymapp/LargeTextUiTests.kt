package at.leonhorner.justanothergymapp

import android.app.Application
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Density
import at.leonhorner.justanothergymapp.core.model.BodyWeightEntry
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.PlanVersion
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
import at.leonhorner.justanothergymapp.ui.theme.JustAnotherGymAppTheme
import java.time.Duration
import java.time.Instant
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * Texts stay whole on a narrow phone with the font at double size. German has the longest words.
 * The screen is very tall, so that all cards are laid out at once.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], application = Application::class, qualifiers = "de-rDE-w360dp-h4000dp-xhdpi")
class LargeTextUiTests {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @get:Rule val folder = TemporaryFolder()

    private val now = Instant.parse("2026-12-24T08:00:00Z")
    private lateinit var store: GymStore

    @Before
    fun openStatistics() {
        store = GymStore(GymLocalStorage(folder.root), LocalMediaStorage(folder.root), { now })
        logWorkouts()
        listOf(79.6 to 7L, 78.2 to 0L).forEach { (weight, daysAgo) ->
            store.saveBodyWeight(BodyWeightEntry(measuredAt = daysAgo(daysAgo), weight = weight))
        }
        compose.setContent {
            val density = LocalDensity.current.density
            CompositionLocalProvider(LocalDensity provides Density(density, fontScale = 2f)) {
                JustAnotherGymAppTheme { FullScreenHost { StatisticsScreen(store) } }
            }
        }
        compose.waitForIdle()
    }

    private fun daysAgo(days: Long) = now.minus(Duration.ofDays(days))

    private fun logWorkouts() {
        val exercise =
            store.saveExercise(
                Exercise(
                    name = "Schrägbankdrücken",
                    primaryMuscles = listOf("Chest"),
                    secondaryMuscles = listOf("Front delts", "Triceps"),
                )
            )
        val variant =
            store.saveVariant(
                Variant(
                    exerciseId = exercise.id,
                    gymAvailability = GymAvailability.allGyms,
                    equipment = "Barbell",
                )
            )
        val day = TrainingDay(name = "Brust und Schultern")
        val version = PlanVersion(createdAt = daysAgo(30), days = listOf(day))
        store.createPlan("Plan", version)
        listOf(8L to 60.0, 1L to 62.5).forEach { (days, weight) ->
            store.saveSession(
                WorkoutSession(
                    planVersionId = version.id,
                    trainingDayId = day.id,
                    startedAt = daysAgo(days),
                    durationSeconds = 3600,
                    exercises =
                        listOf(
                            SessionExercise(
                                variant.id,
                                sets = List(3) { WorkoutSet(SetType.working, weight, 8) },
                            )
                        ),
                )
            )
        }
    }

    private fun shownTexts(): List<TextLayoutResult> =
        compose
            .onAllNodes(
                SemanticsMatcher.keyIsDefined(SemanticsActions.GetTextLayoutResult),
                useUnmergedTree = true,
            )
            .fetchSemanticsNodes()
            .flatMap { node ->
                buildList {
                    node.config
                        .getOrNull(SemanticsActions.GetTextLayoutResult)
                        ?.action
                        ?.let { read -> read(this) }
                }
            }

    /** A line that ends between two letters breaks a word. */
    private fun TextLayoutResult.breaksWord(): Boolean {
        val text = layoutInput.text.text
        return (0 until lineCount - 1).any { line ->
            val end = getLineEnd(line)
            end in 1 until text.length && text[end - 1].isLetter() && text[end].isLetter()
        }
    }

    private fun assertTextsAreWhole() {
        val texts = shownTexts()
        assertTrue(texts.size > 5)
        val damaged =
            texts
                .filter {
                    it.breaksWord() ||
                        it.didOverflowHeight ||
                        (0 until it.lineCount).any(it::isLineEllipsized)
                }
                .map { it.layoutInput.text.text }
        assertEquals(emptyList<String>(), damaged)
    }

    @Test
    fun theStatisticsAreNotCutOff() {
        compose.onNodeWithText("Körpergewicht").assertExists()
        assertTextsAreWhole()
    }

    @Test
    fun theBodyWeightHistoryIsNotCutOff() {
        compose.onNodeWithText("Körpergewicht").performClick()
        compose.waitForIdle()
        compose.onNodeWithText("79,6 kg").assertExists()
        assertTextsAreWhole()
    }
}
