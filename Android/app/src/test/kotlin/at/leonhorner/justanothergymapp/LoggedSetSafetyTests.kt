package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.Gym
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.PlanExercise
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
import at.leonhorner.justanothergymapp.training.ActiveWorkoutController
import java.io.File
import java.time.Instant
import java.util.UUID
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir

/** Sets that were checked off must always end up in the saved workout. */
class LoggedSetSafetyTests {
    @TempDir lateinit var directory: File

    private lateinit var store: GymStore
    private lateinit var gym: Gym
    private lateinit var press: Exercise
    private lateinit var row: Exercise
    private lateinit var pressVariant: Variant
    private lateinit var rowVariant: Variant

    @BeforeEach
    fun createStore() {
        store =
            GymStore(
                storage = GymLocalStorage(directory),
                mediaStorage = LocalMediaStorage(directory),
                now = { Instant.parse("2026-12-22T10:00:00Z") },
            )
        gym = store.addGym("Main")!!
        press = store.saveExercise(Exercise(name = "Chest Press"))
        row = store.saveExercise(Exercise(name = "Cable Row"))
        pressVariant = saveVariant(press)
        rowVariant = saveVariant(row)
    }

    private fun saveVariant(exercise: Exercise): Variant =
        store.saveVariant(
            Variant(
                exerciseId = exercise.id,
                gymAvailability = GymAvailability.allGyms,
                equipment = "Machine",
                weightStep = 2.5,
            )
        )

    private fun startDay(vararg exercises: Exercise, sets: Int = 3): ActiveWorkoutController {
        val day =
            TrainingDay(
                name = "Day",
                exercises =
                    exercises.map {
                        PlanExercise(
                            exerciseId = it.id,
                            sets = sets,
                            repRange = RepRange.HYPERTROPHY,
                        )
                    },
            )
        return ActiveWorkoutController.startPlanDay(day, UUID.randomUUID(), gym.id, store)
    }

    private fun ActiveWorkoutController.log(
        exerciseIndex: Int,
        setIndex: Int,
        weight: Double = 50.0,
    ) = updateSet(exerciseIndex, setIndex, weight, 10, null, confirmCheckOff = true, store = store)

    @Test
    fun aSetCannotBeLoggedBeforeAVariantIsChosen() {
        for (gymId in listOf(gym.id, null)) {
            val exercise = store.saveExercise(Exercise(name = "Without variant"))
            val controller = ActiveWorkoutController.startFreeWorkout("Free", gymId, store)
            controller.addExerciseToSession(exercise.id, store)

            controller.log(0, 0)
            controller.toggleCheckOff(0, 0, store)

            assertFalse(controller.isSetCheckOffEnabled(0, 0))
            assertFalse(controller.state.value.hasLoggedSet)
            assertFalse(controller.currentNotificationSnapshot(store).canCheckOff)
        }
    }

    @Test
    fun setsAreLoggedAndSavedOnceAVariantIsChosen() {
        val exercise = store.saveExercise(Exercise(name = "Without variant"))
        val controller = ActiveWorkoutController.startFreeWorkout("Free", gym.id, store)
        controller.addExerciseToSession(exercise.id, store)
        val variant = saveVariant(exercise)

        controller.selectVariant(0, variant.id, store)
        controller.log(0, 0)

        assertEquals(
            listOf(variant.id to 1),
            controller.buildSession().exercises.map { it.variantId to it.sets.size },
        )
    }

    @Test
    fun skippingAnExerciseKeepsItsLoggedSets() {
        val controller = startDay(press, row)
        controller.log(0, 0)
        controller.log(0, 1)

        controller.toggleSkipExercise(0)

        assertEquals(
            listOf(pressVariant.id to 2),
            controller.buildSession().exercises.map { it.variantId to it.sets.size },
        )
        assertEquals(2, controller.state.value.completedWorkingSetCount)
        assertEquals(5, controller.state.value.totalWorkingSetCount)
    }

    @Test
    fun skippingTheCurrentExerciseMovesOnToTheNextOpenOne() {
        val controller = startDay(press, row)

        controller.toggleSkipExercise(0)

        assertEquals(1, controller.state.value.selectedExerciseIndex)
    }

    @Test
    fun skippingAnotherExerciseKeepsTheSelection() {
        val controller = startDay(press, row)

        controller.toggleSkipExercise(1)

        assertEquals(0, controller.state.value.selectedExerciseIndex)
    }

    @Test
    fun skippingTheLastOpenExerciseKeepsTheSelection() {
        val controller = startDay(press)

        controller.toggleSkipExercise(0)

        assertEquals(0, controller.state.value.selectedExerciseIndex)
        assertTrue(controller.state.value.exercises[0].isSkipped)
    }

    @Test
    fun theNextOpenExerciseIgnoresSkippedAndFinishedOnes() {
        val controller = startDay(press, row, press, sets = 1)
        controller.toggleSkipExercise(1)

        assertEquals(2, controller.nextOpenExerciseIndex(0))

        controller.log(2, 0)
        controller.log(0, 0)
        assertNull(controller.nextOpenExerciseIndex(0))
    }

    @Test
    fun swappingAnUntouchedExerciseReplacesIt() {
        val controller = startDay(press)

        controller.substituteExercise(0, row.id, store)

        assertEquals(listOf(row.id), controller.state.value.exercises.map { it.exerciseId })
        assertEquals(3, controller.state.value.exercises[0].sets.size)
    }

    @Test
    fun swappingAnExerciseWithLoggedSetsKeepsThemAndAddsTheRestToTheNewOne() {
        val controller = startDay(press)
        controller.log(0, 0)

        controller.substituteExercise(0, row.id, store)

        val state = controller.state.value
        assertEquals(
            listOf(press.id to 1, row.id to 2),
            state.exercises.map { it.exerciseId to it.sets.size },
        )
        assertEquals(1, state.selectedExerciseIndex)
        assertEquals(
            listOf(pressVariant.id to 1),
            controller.buildSession().exercises.map { it.variantId to it.sets.size },
        )
    }

    @Test
    fun swappingAFinishedExerciseStillGivesTheNewOneASet() {
        val controller = startDay(press, sets = 1)
        controller.log(0, 0)

        controller.substituteExercise(0, row.id, store)

        assertEquals(listOf(1, 1), controller.state.value.exercises.map { it.sets.size })
    }

    @Test
    fun continuingWithAnotherVariantKeepsLoggedSetsWithTheirOwn() {
        val other = saveVariant(press)
        val controller = startDay(press, row)
        controller.log(0, 0)

        controller.continueWithVariant(0, other.id, store)
        val current = controller.state.value
        assertEquals(1, current.selectedExerciseIndex)
        assertEquals(2, current.exercises[1].sets.size)
        controller.log(1, 0, weight = 20.0)

        assertEquals(
            listOf(pressVariant.id to listOf(50.0), other.id to listOf(20.0)),
            controller.buildSession().exercises.map { ex ->
                ex.variantId to ex.sets.map { it.weight }
            },
        )
    }

    @Test
    fun aDeletedSetStaysDeletedWithAnotherVariantOrExercise() {
        val other = saveVariant(press)
        for (change in
            listOf<(ActiveWorkoutController) -> Unit>(
                { it.continueWithVariant(0, other.id, store) },
                { it.substituteExercise(0, row.id, store) },
            )) {
            val untouched = startDay(press)
            untouched.deleteLastOpenWorkingSet(0, store)
            change(untouched)
            assertEquals(listOf(2), untouched.state.value.exercises.map { it.sets.size })

            val started = startDay(press)
            started.log(0, 0)
            started.deleteLastOpenWorkingSet(0, store)
            change(started)
            assertEquals(listOf(1, 1), started.state.value.exercises.map { it.sets.size })
        }
    }

    @Test
    fun onlyDeletedWorkingSetsThatWereNotRestoredAreMissingWithAnotherVariant() {
        val other = saveVariant(press)
        val controller = startDay(press)
        controller.deleteLastOpenWorkingSet(0, store)
        controller.restoreDeletedSet(store)
        controller.addWarmUpSet(0, store)
        controller.deleteSet(0, 0, store)

        controller.continueWithVariant(0, other.id, store)

        assertEquals(3, controller.state.value.exercises.single().sets.size)
    }

    @Test
    fun selectingAnotherVariantTakesTheLoggedSetsAlong() {
        val other = saveVariant(press)
        val controller = startDay(press)
        controller.log(0, 0)

        controller.selectVariant(0, other.id, store)

        assertEquals(
            listOf(other.id to 1),
            controller.buildSession().exercises.map { it.variantId to it.sets.size },
        )
        // Without a suggestion the open sets start with the logged weight.
        assertEquals(
            listOf(50.0, 50.0, 50.0),
            controller.state.value.exercises.single().sets.map { it.weight },
        )
    }

    @Test
    fun correctingTooFewRepsBringsTheFormerWeightBack() {
        store.saveSession(sessionAt80())
        for (correct in
            listOf<(ActiveWorkoutController) -> Unit>(
                { it.updateSet(0, 0, 80.0, 10, null, confirmCheckOff = false, store = store) },
                { it.toggleCheckOff(0, 0, store) },
            )) {
            val controller = startDay(press)
            val rationale = controller.state.value.exercises.single().rationale
            controller.updateSet(0, 0, 80.0, 1, null, confirmCheckOff = true, store = store)
            assertEquals(
                listOf(77.5, 77.5),
                controller.state.value.exercises.single().sets.drop(1).map { it.weight },
            )

            correct(controller)

            val item = controller.state.value.exercises.single()
            assertEquals(listOf(80.0, 80.0), item.sets.drop(1).map { it.weight })
            assertEquals(listOf(80.0, 80.0), item.sets.drop(1).map { it.suggestedWeight })
            assertEquals(rationale, item.rationale)
        }
    }

    @Test
    fun anOwnWeightIsKeptAfterASetWithTooFewReps() {
        store.saveSession(sessionAt80())
        val controller = startDay(press)
        controller.updateSet(0, 0, 80.0, 1, null, confirmCheckOff = true, store = store)

        controller.updateSet(0, 2, 65.0, 10, null, confirmCheckOff = false, store = store)
        controller.updateSet(0, 1, 70.0, 10, null, confirmCheckOff = true, store = store)

        assertEquals(
            listOf(80.0, 70.0, 65.0),
            controller.state.value.exercises.single().sets.map { it.weight },
        )
    }

    private fun sessionAt80() =
        WorkoutSession(
            startedAt = Instant.parse("2026-12-20T10:00:00Z"),
            durationSeconds = 1800,
            exercises =
                listOf(
                    SessionExercise(
                        variantId = pressVariant.id,
                        sets = List(3) { WorkoutSet(SetType.working, 80.0, 9) },
                    )
                ),
        )
}
