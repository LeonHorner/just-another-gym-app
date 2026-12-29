package at.leonhorner.justanothergymapp.data

import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.search.ExerciseSearch
import java.util.UUID

/** A variant with the names it is shown and found by. */
data class VariantOption(val id: UUID, val exerciseName: String, val equipment: String) {
    val displayName: String
        get() = "$exerciseName · $equipment"
}

fun GymDataSnapshot.variantOptions(
    variants: List<Variant>,
    isGerman: Boolean,
): List<VariantOption> {
    val names = exercises.associate { it.id to it.name }
    return variants
        .map {
            VariantOption(
                it.id,
                names[it.exerciseId] ?: "—",
                AppFormatting.variantDescription(it, isGerman),
            )
        }
        .sortedWith(compareBy(String.CASE_INSENSITIVE_ORDER) { it.displayName })
}

/** Every word has to occur, so that "bank kurz" finds "Bankdrücken · Kurzhantel". */
fun List<VariantOption>.search(query: String): List<VariantOption> {
    val words = query.split(" ").filter { it.isNotBlank() }
    return filter { option -> words.all { ExerciseSearch.contains(option.displayName, it) } }
}

/** The variant that was trained last, which the statistics show first. */
fun GymDataSnapshot.lastTrainedVariantId(): UUID? {
    val known = variants.map { it.id }.toSet()
    return sessions
        .sortedByDescending { it.startedAt }
        .firstNotNullOfOrNull { session ->
            session.exercises.firstOrNull { it.variantId in known }?.variantId
        }
}
