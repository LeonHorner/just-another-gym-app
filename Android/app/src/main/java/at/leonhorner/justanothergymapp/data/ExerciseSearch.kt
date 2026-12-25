package at.leonhorner.justanothergymapp.data

import at.leonhorner.justanothergymapp.core.model.Exercise
import java.text.Normalizer
import java.util.Locale

/** Finds exercises by name or by muscle, in the stored and in the displayed language. */
object ExerciseSearch {
    fun filter(exercises: List<Exercise>, query: String, isGerman: Boolean): List<Exercise> {
        val term = query.trim()
        return exercises
            .filter { exercise ->
                term.isEmpty() ||
                    contains(exercise.name, term) ||
                    (exercise.primaryMuscles + exercise.secondaryMuscles).any { muscle ->
                        contains(muscle, term) ||
                            contains(AppFormatting.localizedMuscle(muscle, isGerman), term)
                    }
            }
            .sortedBy { it.name.lowercase() }
    }

    /** Ignores case and accents, so that "rucken" finds "Rücken". */
    fun contains(text: String, term: String): Boolean = fold(text).contains(fold(term))

    private fun fold(text: String): String =
        Normalizer.normalize(text, Normalizer.Form.NFD)
            .replace(Regex("\\p{Mn}+"), "")
            .lowercase(Locale.ROOT)
            .replace("ß", "ss")
}
