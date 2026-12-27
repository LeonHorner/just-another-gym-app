package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.model.MuscleMap
import at.leonhorner.justanothergymapp.core.model.StandardExerciseCatalog
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test

class MuscleMapTests {
    @Test
    fun showsEveryMuscleGroupOfTheStandardExercises() {
        val used =
            StandardExerciseCatalog.bundled.exercises
                .flatMap { it.primaryMuscles + it.secondaryMuscles }
                .toSet()
        val shown = MuscleMap.bundled.front.muscles.keys + MuscleMap.bundled.back.muscles.keys

        assertEquals(emptySet<String>(), used - shown)
    }
}
