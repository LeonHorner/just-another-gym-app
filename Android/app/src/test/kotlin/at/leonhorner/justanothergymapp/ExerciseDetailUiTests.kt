package at.leonhorner.justanothergymapp

import android.app.Application
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.hasScrollAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.MuscleMap
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.data.MuscleCatalog
import at.leonhorner.justanothergymapp.training.ActiveExerciseItem
import at.leonhorner.justanothergymapp.ui.components.FullScreenHost
import at.leonhorner.justanothergymapp.ui.exercises.ExerciseDetailSheet
import at.leonhorner.justanothergymapp.ui.exercises.ExerciseHistorySheet
import at.leonhorner.justanothergymapp.ui.exercises.VariantEditorSheet
import at.leonhorner.justanothergymapp.ui.theme.JustAnotherGymAppTheme
import at.leonhorner.justanothergymapp.ui.training.ActiveExerciseDetailSheet
import java.time.Instant
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "en-rUS-w393dp-h852dp-xhdpi")
class ExerciseDetailUiTests {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @get:Rule val folder = TemporaryFolder()

    private val now = Instant.parse("2026-12-22T12:00:00Z")
    private val store by lazy {
        GymStore(GymLocalStorage(folder.root), LocalMediaStorage(folder.root), { now })
    }
    private val exercise by lazy {
        store.saveExercise(Exercise(name = "Own Press", primaryMuscles = listOf("Chest")))
    }

    private fun variant(equipment: String, setup: String? = null) =
        store.saveVariant(Variant(exerciseId = exercise.id, equipment = equipment, setup = setup))

    private fun workout(variant: Variant, daysAgo: Long, weight: Double, vararg reps: Int) =
        store.saveSession(
            WorkoutSession(
                startedAt = now.minusSeconds(daysAgo * 86_400),
                exercises =
                    listOf(
                        SessionExercise(
                            variantId = variant.id,
                            sets = reps.map { WorkoutSet(SetType.working, weight, it) },
                        )
                    ),
            )
        )

    private fun show(content: @androidx.compose.runtime.Composable () -> Unit) =
        compose.setContent {
            JustAnotherGymAppTheme { FullScreenHost { content() } }
        }

    @Test
    fun theDetailsShowTheLastThreeWorkoutsAndOpenAllOfThem() {
        val machine = variant("Machine")
        for (daysAgo in 1L..4L) workout(machine, daysAgo, 90.0 - 10 * daysAgo, 10, 9)
        show { ExerciseDetailSheet(store, exercise) {} }

        val list = compose.onNode(hasScrollAction())
        list.performScrollToNode(hasText("Show all 4 workouts"))
        compose.onNodeWithText("80 kg × 10 · 9").assertExists()
        compose.onNodeWithText("60 kg × 10 · 9").assertExists()
        compose.onNodeWithText("50 kg × 10 · 9").assertDoesNotExist()

        compose.onNodeWithText("Show all 4 workouts").performClick()
        compose.onNodeWithText("December 2026").assertExists()
        compose.onNodeWithText("50 kg × 10 · 9").assertExists()
    }

    @Test
    fun theHistoryCanBeLimitedToOneVariantAndThenNamesItsBestSet() {
        val machine = variant("Machine")
        val cable = variant("Cable")
        workout(machine, 1, 70.0, 10)
        workout(machine, 2, 80.0, 8)
        workout(cable, 3, 30.0, 12)
        show { ExerciseHistorySheet(store, exercise.id, initialVariantId = null) {} }
        compose.onNodeWithText("30 kg × 12").assertExists()
        compose.onNodeWithText("Best set on December 20, 2026").assertDoesNotExist()

        compose.onNodeWithText("All variants").performClick()
        compose.onAllNodesWithText("Machine").onLast().performClick()

        compose.onNodeWithText("Best set on December 20, 2026").assertExists()
        compose.onNodeWithText("30 kg × 12").assertDoesNotExist()
    }

    @Test
    fun theInstructionsFollowTheChosenVariant() {
        variant("Machine", setup = "Seat 4\nPad 2")
        variant("Cable", setup = "Rope")
        show { ExerciseDetailSheet(store, exercise) {} }

        val list = compose.onNode(hasScrollAction())
        list.performScrollToNode(hasText("Change instructions for this variant"))
        compose.onNodeWithText("Pad 2").assertExists()
        compose.onNodeWithText("Rope").assertDoesNotExist()

        compose.onNode(hasText("Variant") and hasText("Machine")).performClick()
        compose.onAllNodesWithText("Cable").onLast().performClick()

        compose.onNodeWithText("Rope").assertExists()
        compose.onNodeWithText("Pad 2").assertDoesNotExist()
    }

    @Test
    fun aCustomEquipmentTypeIsAddedAmongTheCustomTypes() {
        val landmine = variant("Landmine")
        show { VariantEditorSheet(store, exercise.id, landmine) {} }
        val headingTop = compose.onNodeWithText("Custom types").getBoundsInRoot().top
        val add = compose.onNodeWithText("Add custom equipment type")

        assertTrue(compose.onNodeWithText("Machine").getBoundsInRoot().top < headingTop)
        assertTrue(compose.onNodeWithText("Landmine").getBoundsInRoot().top > headingTop)
        assertTrue(add.getBoundsInRoot().top > headingTop)

        add.performClick()
        compose.onNodeWithText("New equipment type").assertExists()
    }

    @Test
    fun theWorkoutShowsTheTrainedMusclesBetweenInstructionsAndHistory() {
        val machine = variant("Machine", setup = "Seat 4")
        workout(machine, 1, 80.0, 10)
        val item =
            ActiveExerciseItem(
                exerciseId = exercise.id,
                variantId = machine.id,
                repRange = RepRange(8, 12),
                plannedSets = 1,
                restSeconds = 90,
                sets = emptyList(),
            )
        show { ActiveExerciseDetailSheet(exercise, machine, item, WeightUnit.kg, store) {} }

        val muscles = compose.onNodeWithText("Trained muscles").getBoundsInRoot().top
        assertTrue(compose.onNodeWithText("Seat 4").getBoundsInRoot().top < muscles)
        assertTrue(compose.onNodeWithText("80 kg × 10").getBoundsInRoot().top > muscles)
    }

    @Test
    fun theFigureShowsEveryMuscleGroupOfTheCatalog() {
        val shown = MuscleMap.bundled.front.muscles.keys + MuscleMap.bundled.back.muscles.keys

        assertEquals(MuscleCatalog.all.toSet(), shown)
    }
}
