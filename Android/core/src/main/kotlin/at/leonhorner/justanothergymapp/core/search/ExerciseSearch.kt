package at.leonhorner.justanothergymapp.core.search

import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.Variant
import java.text.Normalizer
import java.util.Locale
import java.util.UUID

/** Narrows a list of exercises down. Conditions that are not set match every exercise. */
data class ExerciseFilter(
    /** Primary muscle groups of which an exercise trains at least one. Empty for every muscle. */
    val muscles: Set<String> = emptySet(),
    /** Types of equipment of which a variant has to use one. Empty for every equipment. */
    val equipment: Set<String> = emptySet(),
    /** Gym in which a variant has to be available. */
    val gymId: UUID? = null,
) {
    val isActive: Boolean
        get() = this != ExerciseFilter()

    /**
     * Equipment and gym have to apply to the same variant: a machine in another gym does not count.
     */
    internal fun matches(
        exercise: Exercise,
        variants: List<Variant>,
        equipmentType: (String) -> String,
    ): Boolean {
        if (muscles.isNotEmpty() && exercise.primaryMuscles.none { it in muscles }) return false
        if (equipment.isEmpty() && gymId == null) return true
        return variants.any {
            it.isAvailable(gymId) &&
                (equipment.isEmpty() || equipmentType(it.equipment) in equipment)
        }
    }

    companion object {
        /** The filter to start with when looking for a substitute: the same primary muscles. */
        fun substituteFor(exercise: Exercise) =
            ExerciseFilter(muscles = exercise.primaryMuscles.toSet())
    }
}

/** Finds exercises by name or by muscle, in the stored and in the displayed language. */
object ExerciseSearch {
    /**
     * Returns the exercises that match the text and the filter, sorted by name.
     *
     * @param excludedId The exercise that is being substituted and therefore not offered.
     * @param localizedMuscle The displayed name of a stored muscle group.
     * @param equipmentType The type behind the stored equipment of a variant, as used in the
     *   filter.
     */
    fun filter(
        exercises: List<Exercise>,
        variants: List<Variant>,
        query: String,
        filter: ExerciseFilter,
        excludedId: UUID?,
        localizedMuscle: (String) -> String,
        equipmentType: (String) -> String,
    ): List<Exercise> {
        val term = query.trim()
        val variantsByExercise = variants.groupBy { it.exerciseId }
        return exercises
            .filter { exercise ->
                exercise.id != excludedId &&
                    filter.matches(
                        exercise,
                        variantsByExercise[exercise.id].orEmpty(),
                        equipmentType,
                    ) &&
                    matches(exercise, term, localizedMuscle)
            }
            .sortedBy { it.name.lowercase() }
    }

    /**
     * Returns the variants that match the text and the filter, sorted by exercise. Every word of
     * the text has to occur in the name of the exercise, its muscles or the description of the
     * variant, so that "bench dumb" finds the dumbbell bench press. Variants without a stored
     * exercise are left out.
     *
     * @param describe The displayed name of a variant.
     */
    fun filterVariants(
        variants: List<Variant>,
        exercises: List<Exercise>,
        query: String,
        filter: ExerciseFilter,
        localizedMuscle: (String) -> String,
        describe: (Variant) -> String,
        equipmentType: (String) -> String,
    ): List<Variant> {
        val words = query.split(Regex("\\s+")).filter { it.isNotEmpty() }
        val exerciseById = exercises.asReversed().associateBy { it.id }
        return variants
            .mapNotNull { variant ->
                val exercise = exerciseById[variant.exerciseId] ?: return@mapNotNull null
                val description = describe(variant)
                val isFound =
                    filter.matches(exercise, listOf(variant), equipmentType) &&
                        words.all {
                            contains(description, it) || matches(exercise, it, localizedMuscle)
                        }
                if (isFound) variant to "${exercise.name} · $description".lowercase() else null
            }
            .sortedBy { it.second }
            .map { it.first }
    }

    private fun matches(
        exercise: Exercise,
        term: String,
        localizedMuscle: (String) -> String,
    ): Boolean =
        term.isEmpty() ||
            contains(exercise.name, term) ||
            (exercise.primaryMuscles + exercise.secondaryMuscles).any {
                contains(it, term) || contains(localizedMuscle(it), term)
            }

    /**
     * Ignores case, accents and hyphens, so that "rucken" finds "Rücken" and both "sit ups" and
     * "situps" find "Sit-ups".
     */
    fun contains(text: String, term: String): Boolean {
        val foldedText = fold(text)
        val foldedTerm = fold(term)
        return listOf(" ", "").any { replacement ->
            replaceHyphens(foldedText, replacement)
                .contains(replaceHyphens(foldedTerm, replacement))
        }
    }

    private fun replaceHyphens(text: String, replacement: String): String =
        text.replace(Regex("\\p{Pd}"), replacement).replace(Regex("\\s+"), " ").trim()

    private fun fold(text: String): String =
        Normalizer.normalize(text, Normalizer.Form.NFD)
            .replace(Regex("\\p{Mn}+"), "")
            .lowercase(Locale.ROOT)
            .replace("ß", "ss")
}
