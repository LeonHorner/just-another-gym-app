package at.leonhorner.justanothergymapp

import android.app.Application
import android.app.NotificationManager
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.hasAnyChild
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.height
import at.leonhorner.justanothergymapp.core.model.BodyWeightEntry
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.data.AppPreferences
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.InMemoryPreferenceBackend
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.training.ActiveWorkoutDraftStore
import at.leonhorner.justanothergymapp.training.ActiveWorkoutSessionManager
import at.leonhorner.justanothergymapp.ui.AppShell
import at.leonhorner.justanothergymapp.ui.theme.JustAnotherGymAppTheme
import at.leonhorner.justanothergymapp.ui.training.EXERCISE_TITLE_ARROW_TAG
import java.io.File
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
import org.robolectric.Shadows.shadowOf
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
    fun openApp() {
        store = GymStore(GymLocalStorage(folder.root), LocalMediaStorage(folder.root), { now })
        logWorkouts()
        listOf(79.6 to 7L, 78.2 to 0L).forEach { (weight, daysAgo) ->
            store.saveBodyWeight(BodyWeightEntry(measuredAt = daysAgo(daysAgo), weight = weight))
        }
        val manager =
            ActiveWorkoutSessionManager(
                compose.activity,
                store,
                ActiveWorkoutDraftStore(File(folder.root, "draft.json")),
            )
        compose.setContent {
            val density = LocalDensity.current.density
            CompositionLocalProvider(LocalDensity provides Density(density, fontScale = 2f)) {
                JustAnotherGymAppTheme {
                    AppShell(store, AppPreferences(InMemoryPreferenceBackend()), manager)
                }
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
        val day =
            TrainingDay(
                name = "Brust und Schultern",
                exercises = listOf(PlanExercise(exercise.id, 3, RepRange(8, 12))),
            )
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
                val results = mutableListOf<TextLayoutResult>()
                val read = node.config.getOrNull(SemanticsActions.GetTextLayoutResult)
                read?.action?.let { it(results) }
                results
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

    private fun openTab(name: String) {
        compose.onNode(hasText(name) and hasClickAction()).performClick()
        compose.waitForIdle()
    }

    @Test
    fun theTrainingTabAndTheTabNamesAreNotCutOff() {
        compose.onNode(hasText("Statistik") and hasClickAction()).assertExists()
        assertTextsAreWhole()
    }

    @Test
    fun theSettingsAreNotCutOff() {
        val notifications = compose.activity.getSystemService(NotificationManager::class.java)
        shadowOf(notifications).setNotificationsEnabled(false)
        store.markNotificationPermissionRequested()
        openTab("Mehr")
        compose.onNodeWithText("Backup importieren").assertExists()
        compose.onNodeWithText("Android-Einstellungen öffnen").assertExists()
        assertTextsAreWhole()
    }

    @Test
    fun theStatisticsAreNotCutOff() {
        openTab("Statistik")
        compose.onNodeWithText("Körpergewicht").assertExists()
        assertTextsAreWhole()
    }

    @Test
    fun theBodyWeightHistoryIsNotCutOff() {
        openTab("Statistik")
        compose.onNodeWithText("Körpergewicht").performClick()
        compose.waitForIdle()
        compose.onNodeWithText("79,6 kg").assertExists()
        assertTextsAreWhole()
    }

    private fun startWithExercise(name: String) {
        store.saveExercise(store.state.value.snapshot.exercises.single().copy(name = name))
        compose.onNodeWithText("Brust und Schultern starten").performClick()
        compose.waitForIdle()
    }

    @Test
    fun theArrowFollowsTheLastWordOfALongName() {
        val name = "Einarmiges Seitheben vorgebeugt am Kabelzug"
        startWithExercise(name)

        val arrow =
            compose
                .onNodeWithTag(EXERCISE_TITLE_ARROW_TAG, useUnmergedTree = true)
                .getUnclippedBoundsInRoot()
        val title =
            compose
                .onNode(hasText(name) and hasAnyChild(hasTestTag(EXERCISE_TITLE_ARROW_TAG)), true)
                .getUnclippedBoundsInRoot()

        // The name has several lines and the arrow is in the last one.
        assertTrue(title.height > arrow.height * 3)
        assertTrue(title.bottom - arrow.bottom < arrow.height)
    }

    @Test
    fun theDetailsOfAnExerciseShowItsWholeName() {
        val name = "Einarmiges Seitheben vorgebeugt am Kabelzug"
        startWithExercise(name)
        compose.onNodeWithContentDescription("Übungsaktionen").performClick()
        compose.onNodeWithText("Details").performClick()
        compose.waitForIdle()

        compose.onNodeWithContentDescription("Variante bearbeiten").assertExists()
        // The pill of the exercise and the title both show the name. Only the pill may shorten it.
        assertTrue(
            shownTexts().any { text ->
                text.layoutInput.text.text == name &&
                    text.lineCount == 2 &&
                    (0 until text.lineCount).none(text::isLineEllipsized)
            }
        )
    }
}
