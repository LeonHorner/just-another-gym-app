package at.leonhorner.justanothergymapp

import android.app.Application
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.Gym
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.ui.components.ExercisePickerSheet
import at.leonhorner.justanothergymapp.ui.components.FullScreenHost
import at.leonhorner.justanothergymapp.ui.theme.JustAnotherGymAppTheme
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Looks for a substitute for the bench press. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], application = Application::class, qualifiers = "en-rUS-w393dp-h852dp-xhdpi")
class ExerciseFilterUiTests {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private val gym = Gym(name = "City Gym")
    private val bench = Exercise(name = "Bench Press", primaryMuscles = listOf("Chest"))
    private val fly = Exercise(name = "Chest Fly", primaryMuscles = listOf("Chest"))
    private val dip = Exercise(name = "Dip", primaryMuscles = listOf("Chest"))
    private val pushUp = Exercise(name = "Push-Up", primaryMuscles = listOf("Chest"))
    private val squat = Exercise(name = "Squat", primaryMuscles = listOf("Quads"))
    private var picked: Exercise? = null

    private fun open(substituted: Exercise?) {
        fun variant(exercise: Exercise, equipment: String, isInGym: Boolean = true) =
            Variant(
                exerciseId = exercise.id,
                equipment = equipment,
                gymAvailability =
                    if (isInGym) GymAvailability.allGyms else GymAvailability.selectedGyms,
            )
        val snapshot =
            GymDataSnapshot(
                WeightUnit.kg,
                listOf(gym),
                listOf(bench, fly, dip, pushUp, squat),
                listOf(
                    variant(bench, "Barbell"),
                    variant(fly, "Cable"),
                    variant(dip, "Machine", isInGym = false),
                    variant(pushUp, "Bodyweight"),
                    variant(squat, "Barbell"),
                ),
            )
        compose.setContent {
            JustAnotherGymAppTheme {
                FullScreenHost {
                    ExercisePickerSheet(
                        snapshot = snapshot,
                        gymId = gym.id,
                        substituted = substituted,
                        onPick = { picked = it },
                        onCreateNew = {},
                        onDismiss = {},
                    )
                }
            }
        }
    }

    private fun assertListed(vararg expected: Exercise) {
        val listed =
            listOf(bench, fly, dip, pushUp, squat).filter {
                compose.onAllNodes(hasText(it.name)).fetchSemanticsNodes().isNotEmpty()
            }
        assertEquals(expected.map { it.name }, listed.map { it.name })
    }

    private fun tap(text: String) {
        compose.onNodeWithText(text).performClick()
        compose.waitForIdle()
    }

    @Test
    fun aSubstituteStartsWithTheSameMuscleAndOneTapShowsAllOthers() {
        open(substituted = bench)
        assertListed(fly, dip, pushUp)

        tap("All exercises")
        assertListed(fly, dip, pushUp, squat)

        tap("Same muscle: Chest")
        assertListed(fly, dip, pushUp)

        tap("Dip")
        assertEquals(dip, picked)
    }

    @Test
    fun severalTypesOfEquipmentCanBeTickedWhileTheMenuStaysOpen() {
        open(substituted = null)

        compose.onNodeWithContentDescription("Equipment: All equipment").performClick()
        tap("Cable")
        tap("Machine")
        compose.onNodeWithText("Done").performScrollTo().performClick()
        compose.waitForIdle()

        compose.onNodeWithContentDescription("Equipment: Machine, Cable").assertExists()
        assertListed(fly, dip)

        compose.onNodeWithText("In City Gym").performScrollTo().performClick()
        compose.waitForIdle()
        assertListed(fly)
    }

    @Test
    fun theFiltersCanBeRemovedWhenNothingMatches() {
        open(substituted = bench)
        compose.onNodeWithText("Search").performTextInput("squat")
        compose.waitForIdle()
        compose.onNodeWithText("No matches").assertExists()

        // Above the list, because the keyboard can cover the button below the message.
        compose.onAllNodes(hasText("Clear filters"))[0].performClick()
        compose.waitForIdle()

        compose.onNodeWithText("No matches").assertDoesNotExist()
        compose.onNodeWithText("1 exercise").assertExists()
    }
}
