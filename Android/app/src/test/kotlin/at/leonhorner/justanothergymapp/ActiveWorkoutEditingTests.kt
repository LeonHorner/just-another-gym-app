package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.GymAvailability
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
import at.leonhorner.justanothergymapp.data.AppFormatting
import at.leonhorner.justanothergymapp.data.GymLocalStorage
import at.leonhorner.justanothergymapp.data.GymStore
import at.leonhorner.justanothergymapp.data.LocalMediaStorage
import at.leonhorner.justanothergymapp.training.ActiveWorkoutController
import at.leonhorner.justanothergymapp.training.ExerciseReorderLayout
import at.leonhorner.justanothergymapp.training.PillBounds
import at.leonhorner.justanothergymapp.training.RestTimerState
import at.leonhorner.justanothergymapp.ui.training.SetTableLayout
import java.io.File
import java.time.Instant
import java.util.Locale
import java.util.UUID
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir
import org.junit.jupiter.params.ParameterizedTest
import org.junit.jupiter.params.provider.CsvSource

/**
 * Changing a running workout: carried weights, removing and reordering exercises. The plan never
 * changes.
 */
class ActiveWorkoutEditingTests {
    private val fixedNow = Instant.parse("2026-12-22T10:00:00Z")

    @TempDir lateinit var tempDir: File
    private lateinit var store: GymStore

    @BeforeEach
    fun createStore() {
        store = GymStore(GymLocalStorage(tempDir), LocalMediaStorage(tempDir), now = { fixedNow })
    }

    private fun startWorkout(
        exerciseCount: Int,
        sets: Int = 2,
        supersetGroups: List<Int?> = List(exerciseCount) { null },
        lastWeight: Double? = null,
        gymId: UUID? = null,
    ): ActiveWorkoutController {
        val planExercises = supersetGroups.mapIndexed { index, group ->
            val exercise = store.saveExercise(Exercise(name = "Exercise $index"))
            val variant =
                store.saveVariant(
                    Variant(
                        exerciseId = exercise.id,
                        gymAvailability = GymAvailability.allGyms,
                        equipment = "Barbell",
                        weightStep = 2.5,
                    )
                )
            if (lastWeight != null) {
                store.saveSession(
                    WorkoutSession(
                        startedAt = fixedNow.minusSeconds(86_400),
                        durationSeconds = 1800,
                        exercises =
                            listOf(
                                SessionExercise(
                                    variant.id,
                                    sets =
                                        List(sets) { WorkoutSet(SetType.working, lastWeight, 8) },
                                )
                            ),
                    )
                )
            }
            PlanExercise(
                exerciseId = exercise.id,
                sets = sets,
                repRange = RepRange(8, 12),
                supersetGroup = group,
            )
        }
        val day = TrainingDay(name = "Day", exercises = planExercises)
        return ActiveWorkoutController.startPlanDay(
            day,
            PlanVersion(createdAt = fixedNow).id,
            gymId,
            store,
        )
    }

    private val ActiveWorkoutController.exercises
        get() = state.value.exercises

    private val ActiveWorkoutController.supersetGroups
        get() = exercises.map { it.supersetGroup }

    private fun ActiveWorkoutController.weights(exercise: Int = 0) =
        exercises[exercise].sets.map { it.weight }

    private fun ActiveWorkoutController.enter(set: Int, weight: Double, log: Boolean) =
        updateSet(0, set, weight, reps = 10, rir = null, confirmCheckOff = log, store = store)

    // Weight unit of the gym

    @Test
    fun suggestionsCanBeLoadedInTheUnitOfTheGymAndKeepTheHistory() {
        val gym = store.addGym("Hotel Gym")!!
        store.setGymWeightUnit(gym.id, WeightUnit.lb)

        val controller = startWorkout(exerciseCount = 1, lastWeight = 80.0, gymId = gym.id)

        val shown =
            controller.weights().map {
                AppFormatting.formatWeight(it, unit = WeightUnit.lb, locale = Locale.US)
            }
        assertEquals(listOf("175 lb", "175 lb"), shown)
        assertEquals(
            80.0,
            store.state.value.snapshot.sessions.single().exercises.single().sets.first().weight,
        )
        assertEquals(
            listOf(80.0, 80.0),
            startWorkout(exerciseCount = 1, lastWeight = 80.0).weights(),
        )
    }

    // Discarding from the finish dialog

    @Test
    fun aCompletedPlanWorkoutCanBeDiscardedAgainAfterSomethingWasAdded() {
        fun completedWorkout() =
            startWorkout(exerciseCount = 1, sets = 1, lastWeight = 60.0).apply {
                enter(set = 0, weight = 60.0, log = true)
            }
        val added = store.saveExercise(Exercise(name = "Added"))

        val withSet = completedWorkout()
        assertFalse(withSet.state.value.canDiscard)
        withSet.addWorkingSet(0, store)
        assertTrue(withSet.state.value.canDiscard)

        val withExercise = completedWorkout()
        withExercise.addExerciseToSession(added.id, store)
        assertTrue(withExercise.state.value.canDiscard)
        withExercise.toggleSkipExercise(1)
        assertFalse(withExercise.state.value.canDiscard)
    }

    @Test
    fun aFreeWorkoutCanAlwaysBeDiscarded() {
        val exercise = store.saveExercise(Exercise(name = "Added"))
        store.saveVariant(
            Variant(
                exerciseId = exercise.id,
                gymAvailability = GymAvailability.allGyms,
                equipment = "Barbell",
                weightStep = 2.5,
            )
        )
        val controller =
            ActiveWorkoutController.startFreeWorkout("Free", gymId = null, store = store)
        controller.addExerciseToSession(exercise.id, store)
        controller.exercises[0].sets.indices.forEach {
            controller.enter(set = it, weight = 60.0, log = true)
        }

        assertTrue(controller.state.value.allPlannedSetsCompleted)
        assertTrue(controller.state.value.canDiscard)
    }

    // Target of the running workout

    @Test
    fun aNewTargetUpdatesOpenSetsAndKeepsLoggedAndEditedOnes() {
        val controller = startWorkout(exerciseCount = 1, sets = 3, lastWeight = 60.0)
        controller.enter(set = 0, weight = 60.0, log = true)
        controller.enter(set = 1, weight = 65.0, log = false)

        controller.updateTarget(0, RepRange(3, 5), restSeconds = 180, store = store)

        val item = controller.exercises[0]
        // Last time every set had 8 repetitions, so the shorter range asks for more
        // weight. The repetitions that match them stop at the upper end of the range.
        assertEquals(listOf(60.0, 65.0, 62.5), controller.weights())
        assertEquals(listOf(10, 10, 5), item.sets.map { it.reps })
        assertEquals(RepRange(3, 5) to 180, item.repRange to item.restSeconds)
    }

    @Test
    fun changingOnlyTheRestKeepsTheSets() {
        val controller = startWorkout(exerciseCount = 1, lastWeight = 60.0)
        val sets = controller.exercises[0].sets

        controller.updateTarget(0, RepRange(8, 12), restSeconds = 0, store = store)

        assertEquals(sets, controller.exercises[0].sets)
        assertEquals(0, controller.exercises[0].restSeconds)
    }

    @ParameterizedTest
    @CsvSource("0, true", "15, false")
    fun aRestOfZeroSecondsStartsNoTimer(restSeconds: Int, isSuppressed: Boolean) {
        val controller = startWorkout(exerciseCount = 1)
        controller.updateTarget(0, RepRange(8, 12), restSeconds, store)
        val suppressed = mutableListOf<Boolean>()
        controller.onSetRestEvent = { suppressed += it.suppressRest }

        controller.enter(set = 0, weight = 40.0, log = true)

        assertEquals(listOf(isSuppressed), suppressed)
    }

    @Test
    fun loggingASetClosesTheUndoBanner() {
        val controller = startWorkout(exerciseCount = 1, sets = 3, lastWeight = 60.0)
        controller.deleteSet(0, 2, store)

        controller.toggleCheckOff(0, 0, store)

        assertNull(controller.state.value.undoDeletedSet)
    }

    @Test
    fun removingASetTakesTheLastOpenWorkingSetAndUndoBringsItBack() {
        val controller = startWorkout(exerciseCount = 1, sets = 3, lastWeight = 60.0)
        controller.addWarmUpSet(0, store)
        listOf(0, 1, 2, 3, 2).forEach { controller.toggleCheckOff(0, it, store) }
        fun ids() = controller.state.value.exercises[0].sets.map { it.id }
        val before = ids()

        controller.deleteLastOpenWorkingSet(0, store)
        assertEquals(listOf(before[0], before[1], before[3]), ids())

        controller.restoreDeletedSet(store)
        assertEquals(before, ids())
    }

    @Test
    fun withoutAnOpenWorkingSetNothingIsRemoved() {
        val controller = startWorkout(exerciseCount = 1, sets = 1, lastWeight = 60.0)
        controller.toggleCheckOff(0, 0, store)
        controller.addWarmUpSet(0, store)

        controller.deleteLastOpenWorkingSet(0, store)

        assertEquals(
            listOf(SetType.warmUp, SetType.working),
            controller.state.value.exercises[0].sets.map { it.type },
        )
        assertNull(controller.state.value.undoDeletedSet)
    }

    @Test
    fun theReferenceWeightIsTheSuggestionOrTheLastLoggedWeight() {
        assertEquals(60.0, startWorkout(exerciseCount = 1, lastWeight = 60.0).referenceWeight(0, 0))

        val withoutHistory = startWorkout(exerciseCount = 1)
        assertNull(withoutHistory.referenceWeight(0, 0))
        withoutHistory.enter(set = 0, weight = 40.0, log = true)
        assertEquals(40.0, withoutHistory.referenceWeight(0, 1))
    }

    // Weight carried over without history

    @Test
    fun withoutHistoryEachLoggedWeightPrefillsTheOpenSets() {
        val controller = startWorkout(exerciseCount = 1, sets = 3)
        assertEquals(listOf(null, null, null), controller.weights())

        controller.enter(set = 0, weight = 40.0, log = true)
        assertEquals(listOf(40.0, 40.0, 40.0), controller.weights())

        controller.enter(set = 1, weight = 45.0, log = true)
        assertEquals(listOf(40.0, 45.0, 45.0), controller.weights())
    }

    @Test
    fun enteredButNotLoggedWeightIsNotCarriedOver() {
        val controller = startWorkout(exerciseCount = 1)

        controller.enter(set = 0, weight = 40.0, log = false)

        assertEquals(listOf(40.0, null), controller.weights())
    }

    @Test
    fun checkingOffWithoutTheInputSheetCarriesTheWeightToo() {
        val controller = startWorkout(exerciseCount = 1)
        controller.enter(set = 0, weight = 40.0, log = false)

        controller.toggleCheckOff(0, 0, store)

        assertEquals(listOf(40.0, 40.0), controller.weights())
    }

    @Test
    fun weightEnteredForALaterSetIsKept() {
        val controller = startWorkout(exerciseCount = 1, sets = 3)
        controller.enter(set = 2, weight = 50.0, log = false)

        controller.enter(set = 0, weight = 40.0, log = true)

        assertEquals(listOf(40.0, 40.0, 50.0), controller.weights())
    }

    @Test
    fun addedSetFollowsLaterWeightChanges() {
        val controller = startWorkout(exerciseCount = 1, sets = 2)
        controller.enter(set = 0, weight = 40.0, log = true)
        controller.addWorkingSet(0, store)

        controller.enter(set = 1, weight = 45.0, log = true)

        assertEquals(listOf(40.0, 45.0, 45.0), controller.weights())
    }

    @Test
    fun suggestionFromHistoryStaysWhenAnotherWeightIsLogged() {
        val controller = startWorkout(exerciseCount = 1, lastWeight = 60.0)

        controller.enter(set = 0, weight = 65.0, log = true)

        assertEquals(listOf(65.0, 60.0), controller.weights())
    }

    // Removing exercises

    @ParameterizedTest
    @CsvSource("1,0,1", "1,2,1", "1,1,2", "2,2,1")
    fun removalKeepsTheSelectionOrFocusesANeighbor(
        selected: Int,
        removed: Int,
        expectedOriginalIndex: Int,
    ) {
        val controller = startWorkout(exerciseCount = 3)
        val ids = controller.exercises.map { it.id }
        controller.selectExercise(selected)

        controller.removeExercise(removed)

        assertEquals(2, controller.exercises.size)
        assertEquals(ids[expectedOriginalIndex], controller.state.value.currentExercise?.id)
    }

    @Test
    fun removingTheOnlyExerciseLeavesAnEmptyWorkoutThatCanBeRestored() {
        val controller = startWorkout(exerciseCount = 1)

        controller.removeExercise(0)
        assertTrue(controller.exercises.isEmpty())
        assertNull(controller.state.value.currentExercise)

        controller.restoreRemovedExercise()
        assertEquals(1, controller.exercises.size)
        assertNull(controller.state.value.undoRemovedExercise)
    }

    @Test
    fun undoRestoresLoggedSetsAtTheOldPosition() {
        val controller = startWorkout(exerciseCount = 3, lastWeight = 60.0)
        controller.toggleCheckOff(0, 0, store)
        val before = controller.exercises

        controller.removeExercise(0)
        assertEquals(0, controller.state.value.completedWorkingSetCount)
        controller.restoreRemovedExercise()

        assertEquals(before, controller.exercises)
        assertEquals(0, controller.state.value.selectedExerciseIndex)
    }

    @Test
    fun removingOneOfAPairUnlinksTheOtherAndUndoLinksThemAgain() {
        val controller = startWorkout(exerciseCount = 3, supersetGroups = listOf(1, 1, null))

        controller.removeExercise(0)
        assertEquals(listOf(null, null), controller.supersetGroups)

        controller.restoreRemovedExercise()
        assertEquals(listOf(1, 1, null), controller.supersetGroups)
    }

    @Test
    fun removingOneOfThreeKeepsTheOtherTwoLinked() {
        val controller = startWorkout(exerciseCount = 3, supersetGroups = listOf(1, 1, 1))

        controller.removeExercise(1)

        assertEquals(listOf(1, 1), controller.supersetGroups)
    }

    @Test
    fun aSupersetInTheMiddleOfAWorkoutContinuesTheNumbering() {
        val controller =
            startWorkout(exerciseCount = 5, supersetGroups = listOf(null, null, 1, 1, null))

        assertEquals(
            listOf("1", "2", "3A", "3B", "4"),
            controller.exercises.indices.map(controller::pillLabel),
        )
    }

    @Test
    fun linkingMovesThePartnerNextToTheExerciseAndKeepsTheSelection() {
        val controller = startWorkout(exerciseCount = 4)
        val ids = controller.exercises.map { it.id }
        controller.selectExercise(2)

        controller.linkSuperset(0, 3)

        assertEquals(listOf(ids[0], ids[3], ids[1], ids[2]), controller.exercises.map { it.id })
        assertEquals(listOf(1, 1, null, null), controller.supersetGroups)
        assertEquals(ids[2], controller.state.value.currentExercise?.id)
    }

    @Test
    fun undoDoesNotLinkAPartnerThatJoinedAnotherSupersetMeanwhile() {
        val controller = startWorkout(exerciseCount = 4, supersetGroups = listOf(2, 2, null, null))
        controller.removeExercise(0)
        controller.linkSuperset(0, 1)

        controller.restoreRemovedExercise()

        assertEquals(listOf(null, 1, 1, null), controller.supersetGroups)
    }

    @Test
    fun deletedSetReturnsToItsExerciseAfterReordering() {
        val controller = startWorkout(exerciseCount = 3)
        val itemId = controller.exercises[0].id
        controller.deleteSet(0, 1, store)
        controller.moveExercise(0, 2)

        controller.restoreDeletedSet(store)

        assertEquals(2, controller.exercises.first { it.id == itemId }.sets.size)
        assertEquals(listOf(2, 2, 2), controller.exercises.map { it.sets.size })
    }

    // Reordering

    @Test
    fun reorderingKeepsSupersetsAndTheSelectedExercise() {
        val controller = startWorkout(exerciseCount = 3, supersetGroups = listOf(1, 1, null))
        controller.selectExercise(1)
        val selectedId = controller.exercises[1].id

        controller.moveExercise(2, 0)

        assertEquals(listOf(null, 1, 1), controller.supersetGroups)
        assertEquals(selectedId, controller.state.value.currentExercise?.id)
    }

    @Test
    fun movingALinkedExerciseAwayTakesOnlyThatExerciseAndDissolvesTheSuperset() {
        val controller = startWorkout(exerciseCount = 3, supersetGroups = listOf(1, 1, null))
        val ids = controller.exercises.map { it.id }

        controller.moveExercise(0, 2)

        assertEquals(listOf(ids[1], ids[2], ids[0]), controller.exercises.map { it.id })
        assertEquals(listOf(null, null, null), controller.supersetGroups)
    }

    @Test
    fun aSplitExerciseNeverStaysInsideTheSupersetOfTheOthers() {
        val controller = startWorkout(exerciseCount = 3, supersetGroups = listOf(1, 1, 1))

        controller.splitSuperset(1)

        assertEquals(listOf(1, 1, null), controller.supersetGroups)
    }

    /** Three pills of width 100 with a gap of 8: centers at 50, 158 and 266. */
    @ParameterizedTest
    @CsvSource("0,0,0", "0,58,0", "0,59,1", "0,167,2", "2,-58,2", "2,-59,1", "2,-400,0")
    fun draggedPillTakesASlotOnceItsLeadingEdgePassesTheCenter(
        source: Int,
        translation: Float,
        target: Int,
    ) {
        val pills = listOf(0f, 108f, 216f).map { PillBounds(it, it + 100f) }

        assertEquals(target, ExerciseReorderLayout.targetIndex(source, translation, pills))
    }

    @Test
    fun onlyPillsBetweenSourceAndTargetMoveAside() {
        val right =
            (0..3).map {
                ExerciseReorderLayout.displacement(
                    it,
                    source = 0,
                    target = 2,
                    draggedWidth = 100f,
                    spacing = 8f,
                )
            }
        val left =
            (0..3).map {
                ExerciseReorderLayout.displacement(
                    it,
                    source = 3,
                    target = 2,
                    draggedWidth = 100f,
                    spacing = 8f,
                )
            }

        assertEquals(listOf(0f, -108f, -108f, 0f), right)
        assertEquals(listOf(0f, 0f, 108f, 0f), left)
    }

    // Comparison with the plan

    private fun ActiveWorkoutController.layout() =
        workoutLayout().map { Triple(it.planIndex, it.workingSets, it.hasLoggedWorkingSet) }

    @Test
    fun theLayoutKeepsTheOriginOfMovedSubstitutedAndAddedExercises() {
        val controller = startWorkout(exerciseCount = 3, sets = 3)
        val other = store.saveExercise(Exercise(name = "Other"))
        controller.enter(set = 0, weight = 60.0, log = true)
        controller.addWarmUpSet(2, store)

        controller.substituteExercise(0, other.id, store)
        controller.addExerciseToSession(other.id, store)
        controller.moveExercise(3, 0)

        val expected =
            listOf(
                Triple(2, 3, false),
                Triple(0, 1, true),
                Triple(0, 2, false),
                Triple(1, 3, false),
                Triple(null, 3, false),
            )
        assertEquals(expected, controller.layout())
    }

    @Test
    fun aRestoredExerciseKeepsItsPlaceInThePlan() {
        val controller = startWorkout(exerciseCount = 2)

        controller.removeExercise(0)
        controller.restoreRemovedExercise()

        assertEquals(listOf(0, 1), controller.workoutLayout().map { it.planIndex })
    }

    @Test
    fun aDraftWithoutPlanPositionsIsNotCompared() {
        val controller = startWorkout(exerciseCount = 2)
        val draft = controller.makeDraft(RestTimerState.Idle)
        val old = draft.copy(exercises = draft.exercises.map { it.copy(planIndex = null) })

        assertEquals(2, ActiveWorkoutController.restore(draft) { fixedNow }.workoutLayout().size)
        assertTrue(ActiveWorkoutController.restore(old) { fixedNow }.workoutLayout().isEmpty())
    }

    // Set table

    @ParameterizedTest
    @CsvSource(
        "300,220,80,PreviousInColumn",
        "300,221,80,PreviousBelow",
        "300,300,80,PreviousBelow",
        "300,301,80,Stacked",
    )
    fun setTableUsesTheFirstLayoutThatShowsEveryValue(
        available: Float,
        cells: Float,
        previous: Float,
        expected: SetTableLayout,
    ) {
        assertEquals(expected, SetTableLayout.choose(available, cells, previous))
    }
}
