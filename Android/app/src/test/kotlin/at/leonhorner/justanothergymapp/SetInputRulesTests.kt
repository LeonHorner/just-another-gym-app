package at.leonhorner.justanothergymapp

import at.leonhorner.justanothergymapp.core.model.WeightKind
import at.leonhorner.justanothergymapp.training.SetInputProblem
import at.leonhorner.justanothergymapp.training.SetInputRules
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Test

class SetInputRulesTests {
    @Test
    fun aSetNeedsAWeightUnlessItIsBodyweight() {
        assertEquals(
            SetInputProblem.MissingWeight,
            SetInputRules.problem(null, 10, WeightKind.absolute),
        )
        assertNull(SetInputRules.problem(0.0, 10, WeightKind.absolute))
        assertNull(SetInputRules.problem(null, 10, WeightKind.bodyweight))
    }

    @Test
    fun aSetNeedsAtLeastOneRepetition() {
        assertEquals(
            SetInputProblem.MissingReps,
            SetInputRules.problem(50.0, null, WeightKind.absolute),
        )
        assertEquals(
            SetInputProblem.MissingReps,
            SetInputRules.problem(50.0, 0, WeightKind.absolute),
        )
        assertNull(SetInputRules.problem(50.0, 1, WeightKind.absolute))
    }

    @Test
    fun fixedWeightsAreOfferedAroundTheWorkingWeight() {
        val fixed = (1..10).map { it * 5.0 }

        assertEquals(
            listOf(20.0, 25.0, 30.0, 35.0, 40.0),
            SetInputRules.quickWeights(30.0, 2.5, fixed),
        )
        assertEquals(
            listOf(5.0, 10.0, 15.0, 20.0, 25.0),
            SetInputRules.quickWeights(5.0, 2.5, fixed),
        )
        assertEquals(
            listOf(30.0, 35.0, 40.0, 45.0, 50.0),
            SetInputRules.quickWeights(60.0, 2.5, fixed),
        )
        assertEquals(
            listOf(5.0, 10.0, 15.0, 20.0, 25.0),
            SetInputRules.quickWeights(null, 2.5, fixed),
        )
        assertEquals(listOf(10.0, 20.0), SetInputRules.quickWeights(20.0, 2.5, listOf(10.0, 20.0)))
    }

    @Test
    fun stepsAreOnlyOfferedAroundAKnownWeight() {
        assertEquals(
            listOf(55.0, 57.5, 60.0, 62.5, 65.0),
            SetInputRules.quickWeights(60.0, 2.5, null),
        )
        assertEquals(listOf(0.0, 2.5, 5.0, 7.5), SetInputRules.quickWeights(2.5, 2.5, null))
        assertEquals(emptyList<Double>(), SetInputRules.quickWeights(null, 2.5, null))
    }
}
