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
