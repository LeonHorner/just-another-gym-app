package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.model.ExerciseInstructions
import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import at.leonhorner.justanothergymapp.core.model.exerciseHistory
import java.time.Instant
import java.util.UUID
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test

class ExerciseHistoryTests {
    private val exerciseId = UUID.randomUUID()

    private fun variant(kind: WeightKind = WeightKind.absolute) =
        Variant(exerciseId = exerciseId, equipment = "Machine", weightKind = kind)

    private fun session(at: Long, vararg exercises: SessionExercise) =
        WorkoutSession(startedAt = Instant.ofEpochSecond(at), exercises = exercises.toList())

    private fun sets(vararg values: Pair<Double?, Int?>) = values.map { (weight, reps) ->
        WorkoutSet(SetType.working, weight, reps)
    }

    @Test
    fun listsEveryWorkoutWithTheVariantsNewestFirstWithTheWorkingSetsOnly() {
        val machine = variant()
        val cable = variant()
        val warmUp = WorkoutSet(SetType.warmUp, 20.0, 10)
        val machineSets = sets(50.0 to 10, 50.0 to 9)
        val cableSets = sets(40.0 to 12)
        val first = session(100, SessionExercise(machine.id, sets = listOf(warmUp) + machineSets))
        val second =
            session(
                200,
                SessionExercise(UUID.randomUUID(), sets = sets(99.0 to 9)),
                SessionExercise(cable.id, sets = cableSets),
            )
        val onlyWarmUp = session(300, SessionExercise(machine.id, sets = listOf(warmUp)))

        val history = listOf(first, onlyWarmUp, second).exerciseHistory(listOf(machine, cable))

        assertEquals(listOf(second.id, first.id), history.map { it.session.id })
        assertEquals(listOf(cable.id, machine.id), history.map { it.variantId })
        assertEquals(listOf(cableSets, machineSets), history.map { it.sets })
    }

    @Test
    fun aWorkoutWithTwoVariantsHasOneEntryForEachARepeatedVariantOnlyOne() {
        val machine = variant()
        val cable = variant()
        val mixed =
            session(
                100,
                SessionExercise(machine.id, sets = sets(50.0 to 10)),
                SessionExercise(cable.id, sets = sets(40.0 to 12)),
                SessionExercise(machine.id, sets = sets(45.0 to 12)),
            )

        val history = listOf(mixed).exerciseHistory(listOf(cable, machine))

        assertEquals(listOf(machine.id, cable.id), history.map { it.variantId })
        assertEquals(sets(50.0 to 10, 45.0 to 12), history.first().sets)
    }

    @Test
    fun theBestSetIsMarkedWhereItWasReachedFirst() {
        /**
         * The index of the marked workout, for one set per workout from the oldest to the newest.
         */
        fun marked(kind: WeightKind, vararg values: Pair<Double?, Int?>): Int? {
            val machine = variant(kind)
            val sessions = values.mapIndexed { index, set ->
                session(index.toLong(), SessionExercise(machine.id, sets = sets(set)))
            }
            val history = sessions.exerciseHistory(listOf(machine))
            val marked = history.singleOrNull { it.bestSet != null }
            return marked?.let { entry -> sessions.indexOfFirst { it.id == entry.session.id } }
        }

        assertEquals(1, marked(WeightKind.absolute, 50.0 to 15, 60.0 to 8, 55.0 to 12))
        assertEquals(1, marked(WeightKind.added, 10.0 to 8, 10.0 to 9, 10.0 to 9))
        // Less assistance is more load.
        assertEquals(1, marked(WeightKind.assisted, 30.0 to 8, 20.0 to 8, 25.0 to 12))
        assertEquals(0, marked(WeightKind.bodyweight, null to 12, null to 11))
        // Sets without a weight or repetitions cannot be compared.
        assertEquals(
            1,
            marked(WeightKind.absolute, null to 20, 40.0 to 10, 90.0 to null, 90.0 to 0),
        )
        assertEquals(null, marked(WeightKind.absolute, null to null, null to 10))
        assertEquals(null, marked(WeightKind.absolute, 50.0 to 10))
    }

    @Test
    fun everyVariantHasItsOwnBestSet() {
        val machine = variant()
        val cable = variant()
        val sessions =
            listOf(machine to 80.0, cable to 30.0, machine to 70.0, cable to 25.0).mapIndexed {
                index,
                (used, weight) ->
                session(index.toLong(), SessionExercise(used.id, sets = sets(weight to 10)))
            }

        val history = sessions.exerciseHistory(listOf(machine, cable))

        assertEquals(listOf(30.0, 80.0), history.mapNotNull { it.bestSet?.weight })
    }

    @Test
    fun splitsInstructionsIntoSteps() {
        fun check(text: String, vararg steps: String) =
            assertEquals(steps.toList(), ExerciseInstructions.steps(text))

        check("")
        check(" \n ")
        check("Sit down.", "Sit down.")
        check("Set the seat. Sit down! Ready?", "Set the seat.", "Sit down!", "Ready?")
        check("Setz dich hin. Über den Kopf.", "Setz dich hin.", "Über den Kopf.")
        // Abbreviations and numbers do not end a sentence.
        check(
            "Griff z. B. Untergriff, ca. 2.5 cm breit.",
            "Griff z. B. Untergriff, ca. 2.5 cm breit.",
        )
        check("Seat 4. Pull down.", "Seat 4.", "Pull down.")
        // Own texts decide with their lines. Markers would repeat the number of the step.
        check(
            "1. Seat 4. Pad 2\n\n2) Pull\n- Breathe\n• Rest",
            "Seat 4. Pad 2",
            "Pull",
            "Breathe",
            "Rest",
        )
        check("One line\n", "One line")
        check("2.5 cm up\n10 reps", "2.5 cm up", "10 reps")
    }
}
