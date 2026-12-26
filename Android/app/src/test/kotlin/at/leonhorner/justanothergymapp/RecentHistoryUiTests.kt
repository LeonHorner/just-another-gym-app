package at.leonhorner.justanothergymapp

import android.app.Application
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.PlanExercise
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.RepRange
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.TrainingDay
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.training.ActiveWorkoutController
import at.leonhorner.justanothergymapp.ui.components.FullScreenHost
import at.leonhorner.justanothergymapp.ui.theme.JustAnotherGymAppTheme
import at.leonhorner.justanothergymapp.ui.training.ActiveExerciseDetailSheet
import java.time.Instant
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "en-rUS-w393dp-h852dp-xhdpi")
class RecentHistoryUiTests {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @get:Rule val folder = TemporaryFolder()

    @Test
    fun theRecentHistoryNamesTheTrainingDay() {
        val now = Instant.parse("2026-12-22T12:00:00Z")
        val store = GymStore(GymLocalStorage(folder.root), LocalMediaStorage(folder.root), { now })
        val exercise = store.saveExercise(Exercise(name = "Bench Press"))
        val variant =
            store.saveVariant(
                Variant(exerciseId = exercise.id, equipment = "Barbell", weightStep = 2.5)
            )
        val planned = listOf(PlanExercise(exercise.id, sets = 1, repRange = RepRange(8, 12)))
        val day = TrainingDay(name = "Upper", exercises = planned)
        val version = PlanVersion(createdAt = now, days = listOf(day))
        store.createPlan("Sample", version)
        val sets = listOf(WorkoutSet(SetType.working, 80.0, 8))
        val done = listOf(SessionExercise(variantId = variant.id, sets = sets))
        store.saveSession(
            WorkoutSession(
                planVersionId = version.id,
                trainingDayId = day.id,
                startedAt = now.minusSeconds(86_400),
                exercises = done,
            )
        )
        store.saveSession(
            WorkoutSession(startedAt = now.minusSeconds(3 * 86_400), exercises = done)
        )
        val item =
            ActiveWorkoutController.startPlanDay(day, version.id, null, store)
                .state
                .value
                .exercises
                .single()

        compose.setContent {
            JustAnotherGymAppTheme {
                FullScreenHost {
                    ActiveExerciseDetailSheet(exercise, variant, item, WeightUnit.kg, store) {}
                }
            }
        }

        compose.onNodeWithText("Upper · Dec 21, 2026").assertExists()
        compose.onNodeWithText("Free workout · Dec 19, 2026").assertExists()
    }
}
