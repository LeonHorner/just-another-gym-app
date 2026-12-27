package at.leonhorner.justanothergymapp

import android.app.Application
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isDialog
import androidx.compose.ui.test.isToggleable
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.ui.components.FullScreenHost
import at.leonhorner.justanothergymapp.ui.exercises.ExerciseDetailSheet
import at.leonhorner.justanothergymapp.ui.exercises.LocalIsWorkoutRunning
import at.leonhorner.justanothergymapp.ui.exercises.MergeVariantsSheet
import at.leonhorner.justanothergymapp.ui.exercises.VariantEditorSheet
import at.leonhorner.justanothergymapp.ui.settings.GymVariantsSheet
import at.leonhorner.justanothergymapp.ui.theme.JustAnotherGymAppTheme
import java.time.Instant
import java.util.UUID
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** One machine can stand in several gyms and carries its own name. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "en-rUS-w393dp-h852dp-xhdpi")
class GymVariantsUiTests {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @get:Rule val folder = TemporaryFolder()

    private val store by lazy {
        GymStore(
            GymLocalStorage(folder.root),
            LocalMediaStorage(folder.root),
            { Instant.parse("2026-12-22T12:00:00Z") },
        )
    }
    private val exercise by lazy { store.saveExercise(Exercise(name = "Own Press")) }

    private fun variant(id: UUID) = store.state.value.snapshot.variants.first { it.id == id }

    private fun show(content: @androidx.compose.runtime.Composable () -> Unit) =
        compose.setContent {
            JustAnotherGymAppTheme { FullScreenHost { content() } }
        }

    @Test
    fun severalMachinesAreAssignedAndRemovedInOneChecklist() {
        val north = store.addGym("North")!!
        val south = store.addGym("South")!!
        val press =
            store.saveVariant(
                Variant(
                    exerciseId = exercise.id,
                    gymIds = listOf(north.id),
                    equipment = "Machine",
                    name = "Technogym",
                )
            )
        val sled =
            store.saveVariant(
                Variant(exerciseId = exercise.id, gymIds = listOf(south.id), equipment = "Sled")
            )
        show { GymVariantsSheet(store, south) {} }
        val pressRow = compose.onNode(isToggleable() and hasText("Technogym · Machine"))
        val sledRow = compose.onNode(isToggleable() and hasText("Sled"))
        pressRow.assertIsOff()
        sledRow.assertIsOn()
        compose.onNodeWithText("Also at North", substring = true).assertExists()

        pressRow.performClick()
        sledRow.performClick()

        pressRow.assertIsOn()
        sledRow.assertIsOff()
        assertEquals(listOf(north.id, south.id), variant(press.id).gymIds)
        assertEquals(emptyList<Any>(), variant(sled.id).gymIds)
    }

    @Test
    fun theDetailsShowTheNameAndTheEquipmentOfAVariant() {
        store.saveVariant(
            Variant(exerciseId = exercise.id, equipment = "Machine", name = "Technogym")
        )
        show { ExerciseDetailSheet(store, exercise) {} }

        compose.onNodeWithText("Technogym").assertExists()
        compose.onNodeWithText("Machine · ", substring = true).assertExists()
    }

    @Test
    fun aNewVariantCopiesTheValuesButNotTheNameOfAnotherOne() {
        val template =
            store.saveVariant(
                Variant(
                    exerciseId = exercise.id,
                    equipment = "Hack Squat",
                    weightStep = 7.5,
                    baseWeight = 40.0,
                    settings = "Seat 4",
                    name = "Technogym",
                )
            )
        var saved: Variant? = null
        show { VariantEditorSheet(store, exercise.id, null, onSaved = { saved = it }) {} }

        compose.onNodeWithText("Copy values from…").performClick()
        compose.onNodeWithText("Technogym").performClick()
        compose.onNodeWithText("Save").performClick()

        assertEquals("Hack Squat", saved?.equipment)
        assertEquals(7.5, saved?.weightStep)
        assertEquals(40.0, saved?.baseWeight)
        assertEquals("", saved?.settings)
        assertNull(saved?.name)
        assertEquals(template, variant(template.id))
    }

    private fun duplicates(): Pair<Variant, Variant> {
        val variants =
            listOf("North", "South").mapIndexed { index, name ->
                val variant =
                    store.saveVariant(
                        Variant(
                            exerciseId = exercise.id,
                            gymIds = listOf(store.addGym(name)!!.id),
                            equipment = "Machine",
                        ),
                        localMediaFilenames = listOf("$name.jpg"),
                    )
                store.saveSession(
                    WorkoutSession(
                        startedAt = Instant.ofEpochSecond(index * 86_400L),
                        exercises =
                            listOf(
                                SessionExercise(
                                    variantId = variant.id,
                                    sets = listOf(WorkoutSet(SetType.working, 80.0, 10)),
                                )
                            ),
                    )
                )
                variant
            }
        return variants[0] to variants[1]
    }

    @Test
    fun duplicateMachinesAreCombinedIntoTheOneTrainedLast() {
        val (north, south) = duplicates()
        show { MergeVariantsSheet(store, exercise.id) {} }
        compose.onNodeWithText("Combine").assertIsNotEnabled()

        compose.onNode(isToggleable() and hasText("North", substring = true)).performClick()
        compose.onNode(isToggleable() and hasText("South", substring = true)).performClick()
        compose.onNodeWithText("North, South · 2 workouts").assertExists()
        compose.onNodeWithText("Combine").performClick()
        compose.onNode(hasText("Combine") and hasAnyAncestor(isDialog())).performClick()

        val state = store.state.value
        assertEquals(
            listOf(south.copy(gymIds = south.gymIds + north.gymIds)),
            state.snapshot.variants,
        )
        assertEquals(
            listOf(south.id, south.id),
            state.snapshot.sessions.flatMap { it.exercises }.map { it.variantId },
        )
        assertEquals(
            mapOf(south.id to listOf("South.jpg", "North.jpg")),
            state.localMediaByVariant,
        )
    }

    @Test
    fun machinesAreNotCombinedDuringAWorkout() {
        duplicates()
        show {
            CompositionLocalProvider(LocalIsWorkoutRunning provides true) {
                MergeVariantsSheet(store, exercise.id) {}
            }
        }
        compose.onNode(isToggleable() and hasText("North", substring = true)).performClick()
        compose.onNode(isToggleable() and hasText("South", substring = true)).performClick()

        compose.onNodeWithText("Combine").assertIsNotEnabled()
        compose.onNodeWithText("running workout", substring = true).assertExists()
    }
}
