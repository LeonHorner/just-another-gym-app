package at.leonhorner.justanothergymapp.data

import at.leonhorner.justanothergymapp.core.model.Exercise
import java.text.Normalizer
import java.util.Locale

/** Finds exercises by name or by muscle, in the stored and in the displayed language. */
object ExerciseSearch {
    fun filter(exercises: List<Exercise>, query: String, isGerman: Boolean): List<Exercise> {
        val term = fold(query.trim())
        return exercises
            .filter { exercise ->
                term.isEmpty() || fold(exercise.name).contains(term) ||
                    (exercise.primaryMuscles + exercise.secondaryMuscles).any { muscle ->
                        fold(muscle).contains(term) || fold(AppFormatting.localizedMuscle(muscle, isGerman)).contains(term)
                    }
            }
            .sortedBy { it.name.lowercase() }
    }

    /** Ignores case and accents, so that "rucken" finds "Rücken". */
    private fun fold(text: String): String =
        Normalizer.normalize(text, Normalizer.Form.NFD).replace(Regex("\\p{Mn}+"), "").lowercase(Locale.ROOT).replace("ß", "ss")
}
