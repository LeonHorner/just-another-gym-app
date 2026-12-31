package at.leonhorner.justanothergymapp

import android.app.Application
import androidx.activity.ComponentActivity
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.data.WorkoutColumn
import at.leonhorner.justanothergymapp.training.ActiveExerciseItem
import at.leonhorner.justanothergymapp.training.ActiveSetRow
import at.leonhorner.justanothergymapp.ui.theme.JustAnotherGymAppTheme
import at.leonhorner.justanothergymapp.ui.training.SetTable
import java.util.UUID
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** The column with the estimated 10RM. The last session was three sets of 60 kg × 12. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], application = Application::class, qualifiers = "en-rUS-w393dp-h852dp-xhdpi")
class SetTableUiTests {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private fun show(
        sets: List<ActiveSetRow>,
        column: WorkoutColumn = WorkoutColumn.TenRM,
        kind: WeightKind = WeightKind.absolute,
        previous: List<WorkoutSet> = List(3) { WorkoutSet(SetType.working, 60.0, 12) },
    ) {
        compose.setContent {
            JustAnotherGymAppTheme {
                SetTable(
                    item =
                        ActiveExerciseItem(
                            exerciseId = UUID.randomUUID(),
                            variantId = null,
                            repRange = RepRange(8, 12),
                            plannedSets = sets.size,
                            restSeconds = 120,
                            sets = sets,
                            previousSets = previous,
                        ),
                    weightKind = kind,
                    weightUnit = WeightUnit.kg,
                    column = column,
                    completedForeground = Color.Green,
                    canCheckOff = { false },
                    onCheckOff = {},
                    onEditValues = {},
                    onAddWarmUp = {},
                    onAddSet = {},
                    onRemoveSet = {},
                    onEditRest = {},
                )
            }
        }
        compose.waitForIdle()
    }

    private fun working(weight: Double?, reps: Int) =
        ActiveSetRow(type = SetType.working, weight = weight, reps = reps)

    private fun assertSpoken(text: String) {
        compose.onNodeWithContentDescription(text).assertIsDisplayed()
    }

    @Test
    fun eachSetIsComparedWithTheSameSetOfTheLastSession() {
        show(listOf(working(62.5, 11), working(62.5, 10), working(62.5, 9)))

        assertSpoken("Set 1, Estimated 10RM: 64.1, better than last time, +1.1")
        assertSpoken("Set 2, Estimated 10RM: 62.5, about the same as last time")
        assertSpoken("Set 3, Estimated 10RM: 60.9, less than last time, −2.1")
    }

    @Test
    fun aSetWithoutAPreviousOneShowsOnlyThe10RM() {
        show(listOf(working(60.0, 10)), previous = emptyList())

        assertSpoken("Set 1, Estimated 10RM: 60")
    }

    @Test
    fun bodyweightSetsAreComparedByRepetitions() {
        show(
            listOf(working(null, 9)),
            kind = WeightKind.bodyweight,
            previous = listOf(WorkoutSet(SetType.working, null, 8)),
        )

        assertSpoken("Set 1, Estimated 10RM: —, better than last time, +1")
    }

    @Test
    fun withoutTheColumnThereIsNo10RM() {
        show(listOf(working(60.0, 10)), column = WorkoutColumn.None)

        compose.onNodeWithText("10RM").assertDoesNotExist()
    }
}
