package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.Plan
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
import at.leonhorner.justanothergymapp.data.PlanDraft
import at.leonhorner.justanothergymapp.training.ActiveWorkoutController
import java.io.File
import java.time.Instant
import java.util.UUID
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir

class PlannedWarmUpTests {
    private val fixedNow = Instant.parse("2026-12-22T10:00:00Z")
    private val warmUp = SetType.warmUp
    private val working = SetType.working

    private lateinit var store: GymStore
    private lateinit var press: Variant
    private lateinit var dumbbells: Variant
    private lateinit var row: Variant

    /** The barbell press and the row have a history, the dumbbell press has none. */
    @BeforeEach
    fun setUp(@TempDir dir: File) {
        store =
            GymStore(
                storage = GymLocalStorage(dir),
                mediaStorage = LocalMediaStorage(dir),
                now = { fixedNow },
            )
        val pressId = store.saveExercise(Exercise(name = "Bench Press")).id
        press = saveVariant(pressId, "Barbell")
        dumbbells = saveVariant(pressId, "Dumbbells")
        row = saveVariant(store.saveExercise(Exercise(name = "Row")).id, "Cable")
        store.saveSession(
            WorkoutSession(
                startedAt = fixedNow.minusSeconds(86_400),
                durationSeconds = 1800,
                exercises =
                    listOf(press to 60.0, row to 40.0).map { (variant, weight) ->
                        SessionExercise(
                            variantId = variant.id,
                            sets = listOf(WorkoutSet(working, weight, 10)),
                        )
                    },
            )
        )
    }

    private fun saveVariant(exerciseId: UUID, equipment: String) =
        store.saveVariant(
            Variant(
                exerciseId = exerciseId,
                gymAvailability = GymAvailability.allGyms,
                equipment = equipment,
                weightStep = 2.5,
            )
        )

    private fun start(exerciseId: UUID, warmUpSets: Int) =
        ActiveWorkoutController.startPlanDay(
            TrainingDay(
                name = "Push",
                exercises =
                    listOf(
                        PlanExercise(exerciseId, 2, RepRange.HYPERTROPHY, warmUpSets = warmUpSets)
                    ),
            ),
            UUID.randomUUID(),
            null,
            store,
        )

    private fun ActiveWorkoutController.item(index: Int = 0) = state.value.exercises[index]

    private fun ActiveWorkoutController.types(index: Int = 0) = item(index).sets.map { it.type }

    private fun ActiveWorkoutController.values() =
        item().sets.map { listOf(it.type, it.weight, it.reps, it.suggestedWeight) }

    @Test
    fun aWorkoutStartsWithTheSameSetsAsAfterAddingThemByHand() {
        val byHand = start(press.exerciseId, warmUpSets = 0)
        repeat(2) { byHand.addWarmUpSet(0, store) }

        val planned = start(press.exerciseId, warmUpSets = 2)

        assertEquals(listOf(warmUp, warmUp, working, working), planned.types())
        assertEquals(byHand.values(), planned.values())
    }

    @Test
    fun plannedWarmUpSetsDoNotCountAsWorkingSets() {
        val planned = start(press.exerciseId, warmUpSets = 2)

        assertEquals(2, planned.item().plannedSets)
        assertEquals(listOf(2), planned.workoutLayout().map { it.workingSets })
    }

    @Test
    fun withoutAVariantTheSetsAreThereWithoutAWeight() {
        val squat = store.saveExercise(Exercise(name = "Squat"))

        val controller = start(squat.id, warmUpSets = 1)

        assertEquals(listOf(warmUp, working, working), controller.types())
        assertNull(controller.item().sets[0].weight)
        assertEquals(8, controller.item().sets[0].reps)
    }

    @Test
    fun choosingTheFirstVariantKeepsTheNumberOfWarmUpSets() {
        val squat = store.saveExercise(Exercise(name = "Squat"))
        val controller = start(squat.id, warmUpSets = 1)

        controller.selectVariant(0, saveVariant(squat.id, "Barbell").id, store)

        assertEquals(listOf(warmUp, working, working), controller.types())
    }

    @Test
    fun openWarmUpSetsGetTheValuesOfAnotherVariant() {
        val controller = start(press.exerciseId, warmUpSets = 1)

        controller.selectVariant(0, dumbbells.id, store)

        assertEquals(listOf(warmUp, working, working), controller.types())
        assertNull(controller.item().sets[0].weight)
    }

    @Test
    fun openWarmUpSetsGetTheValuesOfAnotherExercise() {
        val byHand = start(row.exerciseId, warmUpSets = 0).apply { addWarmUpSet(0, store) }
        val controller = start(press.exerciseId, warmUpSets = 1)

        controller.substituteExercise(0, row.exerciseId, store)

        assertEquals(byHand.values(), controller.values())
    }

    @Test
    fun aDeletedWarmUpSetStaysAwayWhenTheVariantChanges() {
        val controller = start(press.exerciseId, warmUpSets = 2)
        controller.deleteSet(0, 1, store)

        controller.selectVariant(0, dumbbells.id, store)

        assertEquals(listOf(warmUp, working, working), controller.types())
    }

    @Test
    fun aDeletedWarmUpSetStaysAwayWhenTheExerciseChanges() {
        val controller = start(press.exerciseId, warmUpSets = 2)
        controller.deleteSet(0, 1, store)

        controller.substituteExercise(0, row.exerciseId, store)

        assertEquals(listOf(warmUp, working, working), controller.types())
    }

    @Test
    fun aDeletedWarmUpSetStaysAwayWhenOnlyTheNextSetsUseAnotherVariant() {
        val controller = start(press.exerciseId, warmUpSets = 1)
        controller.deleteSet(0, 0, store)

        controller.continueWithVariant(0, dumbbells.id, store)

        assertEquals(listOf(working, working), controller.types())
    }

    @Test
    fun undoBringsADeletedWarmUpSetBack() {
        val controller = start(press.exerciseId, warmUpSets = 1)
        val before = controller.item().sets
        controller.deleteSet(0, 0, store)

        controller.restoreDeletedSet(store)

        assertEquals(before, controller.item().sets)
    }

    @Test
    fun aRestoredWarmUpSetFollowsTheExerciseAgain() {
        val controller = start(press.exerciseId, warmUpSets = 1)
        controller.deleteSet(0, 0, store)
        controller.restoreDeletedSet(store)

        controller.substituteExercise(0, row.exerciseId, store)

        assertEquals(listOf(warmUp, working, working), controller.types())
    }

    @Test
    fun aLoggedWarmUpSetStaysAsItIsWhenTheVariantChanges() {
        val controller = start(press.exerciseId, warmUpSets = 2)
        controller.toggleCheckOff(0, 0, store)
        val logged = controller.item().sets[0]

        controller.selectVariant(0, dumbbells.id, store)

        assertEquals(listOf(warmUp, warmUp, working, working), controller.types())
        assertEquals(logged, controller.item().sets[0])
        assertNull(controller.item().sets[1].weight)
    }

    @Test
    fun aLoggedWarmUpSetIsNotPlannedAgainForAnotherExercise() {
        val controller = start(press.exerciseId, warmUpSets = 2)
        controller.toggleCheckOff(0, 0, store)
        val logged = controller.item().sets[0]

        controller.substituteExercise(0, row.exerciseId, store)

        assertEquals(listOf(logged), controller.item().sets)
        assertEquals(listOf(warmUp, working, working), controller.types(1))
    }

    /** An exercise that was last done four weeks ago, so that a lighter start is suggested. */
    private fun saveExerciseAfterBreak(): UUID {
        val squat = saveVariant(store.saveExercise(Exercise(name = "Squat")).id, "Barbell")
        store.saveSession(
            WorkoutSession(
                startedAt = fixedNow.minusSeconds(28 * 86_400),
                exercises =
                    listOf(
                        SessionExercise(
                            variantId = squat.id,
                            sets = listOf(WorkoutSet(working, 100.0, 10)),
                        )
                    ),
            )
        )
        return squat.exerciseId
    }

    @Test
    fun openWarmUpSetsFollowALighterStart() {
        val squatId = saveExerciseAfterBreak()
        val byHand = start(squatId, warmUpSets = 0)
        byHand.applyManualStagnationReset(0, store)
        byHand.addWarmUpSet(0, store)
        val controller = start(squatId, warmUpSets = 1)

        controller.applyManualStagnationReset(0, store)

        assertEquals(90.0, controller.item().sets.last().weight)
        assertEquals(byHand.values(), controller.values())
    }

    @Test
    fun anEditedWarmUpSetKeepsItsWeightAtALighterStart() {
        val controller = start(saveExerciseAfterBreak(), warmUpSets = 1)
        controller.updateSet(0, 0, 20.0, 10, null, confirmCheckOff = false, store = store)

        controller.applyManualStagnationReset(0, store)

        assertEquals(20.0, controller.item().sets[0].weight)
    }

    @Test
    fun changingOnlyTheNumberMakesANewPlanVersionWhichKeepsIt() {
        val day =
            TrainingDay(
                name = "Push",
                exercises = listOf(PlanExercise(press.exerciseId, 3, RepRange.HYPERTROPHY)),
            )
        val plan =
            Plan(
                name = "Plan",
                versions = listOf(PlanVersion(createdAt = fixedNow, days = listOf(day))),
            )
        val original = PlanDraft.of(plan, "Day 1")
        val draft = original.updateExercise(0, 0) { it.copy(warmUpSets = 1) }

        assertTrue(draft.needsNewVersion(original))
        val version = draft.toVersion(fixedNow, reasonFallback = "Changed") { "Day $it" }
        assertEquals(listOf(1), version.days[0].exercises.map { it.warmUpSets })
        assertEquals(
            draft,
            PlanDraft.of(plan.copy(versions = listOf(version)), "Day 1"),
        )
    }
}
