package at.leonhorner.justanothergymapp.core

import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.search.ExerciseFilter
import at.leonhorner.justanothergymapp.core.search.ExerciseSearch
import java.util.UUID
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class ExerciseSearchTests {
    private val cityGym = UUID.randomUUID()
    private val homeGym = UUID.randomUUID()
    private val benchPress =
        Exercise(
            name = "Bench Press",
            primaryMuscles = listOf("Chest"),
            secondaryMuscles = listOf("Triceps"),
        )
    private val chestFly = Exercise(name = "Chest Fly", primaryMuscles = listOf("Chest"))
    private val pushdown = Exercise(name = "Pushdown", primaryMuscles = listOf("Triceps"))
    private val stretching = Exercise(name = "Stretching")

    private val variants =
        listOf(
            Variant(
                exerciseId = benchPress.id,
                gymAvailability = GymAvailability.allGyms,
                equipment = "Barbell",
            ),
            Variant(
                exerciseId = benchPress.id,
                gymIds = listOf(homeGym),
                equipment = "Machine",
            ),
            Variant(
                exerciseId = chestFly.id,
                gymIds = listOf(cityGym),
                equipment = "Machine (Hall 2)",
            ),
            Variant(exerciseId = pushdown.id, gymIds = listOf(homeGym), equipment = "Cable"),
        )

    private fun find(
        query: String = "",
        filter: ExerciseFilter = ExerciseFilter(),
        excludedId: UUID? = null,
    ) =
        ExerciseSearch.filter(
                exercises = listOf(stretching, pushdown, chestFly, benchPress),
                variants = variants,
                query = query,
                filter = filter,
                excludedId = excludedId,
                localizedMuscle = { if (it == "Chest") "Brust" else it },
                equipmentType = { if (it.startsWith("Machine")) "Machine" else it },
            )
            .map { it.name }

    @Test
    fun withoutTextAndFilterEveryExerciseIsListedByName() {
        assertEquals(listOf("Bench Press", "Chest Fly", "Pushdown", "Stretching"), find())
        assertFalse(ExerciseFilter().isActive)
    }

    @Test
    fun theMuscleFilterGoesByThePrimaryMusclesOnly() {
        fun of(vararg muscles: String) = find(filter = ExerciseFilter(muscles = muscles.toSet()))

        assertEquals(listOf("Bench Press", "Chest Fly"), of("Chest"))
        assertEquals(listOf("Pushdown"), of("Triceps"))
        assertEquals(listOf("Bench Press", "Chest Fly", "Pushdown"), of("Chest", "Triceps"))
        assertEquals(emptyList<String>(), of("Calves"))
    }

    @Test
    fun theEquipmentFilterComparesTheTypeOfTheEquipment() {
        fun of(vararg equipment: String) =
            find(filter = ExerciseFilter(equipment = equipment.toSet()))

        assertEquals(listOf("Bench Press", "Chest Fly"), of("Machine"))
        assertEquals(listOf("Pushdown"), of("Cable"))
        assertEquals(listOf("Bench Press", "Pushdown"), of("Cable", "Barbell"))
        assertEquals(emptyList<String>(), of("Kettlebell"))
    }

    @Test
    fun theGymFilterKeepsExercisesWithAVariantForThisGymOrForAllGyms() {
        fun of(gymId: UUID) = find(filter = ExerciseFilter(gymId = gymId))

        assertEquals(listOf("Bench Press", "Chest Fly"), of(cityGym))
        assertEquals(listOf("Bench Press", "Pushdown"), of(homeGym))
        assertEquals(listOf("Bench Press"), of(UUID.randomUUID()))
    }

    @Test
    fun equipmentAndGymHaveToApplyToTheSameVariant() {
        val filter = ExerciseFilter(equipment = setOf("Machine"), gymId = cityGym)

        assertEquals(listOf("Chest Fly"), find(filter = filter))
    }

    @Test
    fun textAndFiltersHaveToMatchTogether() {
        val chest = ExerciseFilter(muscles = setOf("Chest"))

        assertEquals(listOf("Chest Fly"), find("fly", chest))
        assertEquals(listOf("Bench Press"), find("triceps", chest))
        assertEquals(
            listOf("Bench Press"),
            find("brust", ExerciseFilter(equipment = setOf("Barbell"))),
        )
        assertEquals(emptyList<String>(), find("pushdown", chest))
    }

    @Test
    fun aSubstituteTrainsTheSamePrimaryMuscleAndIsAnotherExercise() {
        val filter = ExerciseFilter.substituteFor(benchPress)

        assertTrue(filter.isActive)
        assertEquals(listOf("Chest Fly"), find(filter = filter, excludedId = benchPress.id))
        assertEquals(
            listOf("Chest Fly", "Pushdown", "Stretching"),
            find(excludedId = benchPress.id),
        )
    }

    @Test
    fun anExerciseWithoutMusclesStartsWithAllSubstitutes() {
        val filter = ExerciseFilter.substituteFor(stretching)

        assertFalse(filter.isActive)
        assertEquals(
            listOf("Bench Press", "Chest Fly", "Pushdown"),
            find(filter = filter, excludedId = stretching.id),
        )
    }

    private fun findVariants(query: String = "", filter: ExerciseFilter = ExerciseFilter()) =
        ExerciseSearch.filterVariants(
                variants = variants,
                exercises = listOf(stretching, pushdown, chestFly, benchPress),
                query = query,
                filter = filter,
                localizedMuscle = { if (it == "Chest") "Brust" else it },
                describe = { it.equipment },
                equipmentType = { if (it.startsWith("Machine")) "Machine" else it },
            )
            .map { it.equipment }

    @Test
    fun everyWordFindsAVariantByExerciseMuscleOrEquipment() {
        assertEquals(listOf("Barbell", "Machine", "Machine (Hall 2)", "Cable"), findVariants())
        assertEquals(listOf("Machine"), findVariants("bench mach"))
        assertEquals(listOf("Machine (Hall 2)"), findVariants(" brust  hall "))
        assertEquals(emptyList<String>(), findVariants("bench cable"))
    }

    @Test
    fun equipmentAndGymNarrowTheVariantsOfAnExerciseDown() {
        assertEquals(
            listOf("Machine"),
            findVariants(filter = ExerciseFilter(equipment = setOf("Machine"), gymId = homeGym)),
        )
        assertEquals(
            listOf("Cable"),
            findVariants(filter = ExerciseFilter(muscles = setOf("Triceps"))),
        )
    }
}
