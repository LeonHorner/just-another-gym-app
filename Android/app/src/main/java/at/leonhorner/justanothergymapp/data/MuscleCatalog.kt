package at.leonhorner.justanothergymapp.data

import at.leonhorner.justanothergymapp.core.statistics.PlannedMuscle

/**
 * Muscle groups offered for an exercise. Stored values stay English and are localized for display
 * only.
 */
object MuscleCatalog {
    val all: List<String> =
        listOf(
            "Chest",
            "Back",
            "Triceps",
            "Biceps",
            "Front Delts",
            "Side Delts",
            "Rear Delts",
            "Traps",
            "Forearms",
            "Quads",
            "Hamstrings",
            "Glutes",
            "Adductors",
            "Lower Back",
            "Calves",
            "Abs",
        )

    /** Groups that a plan does not train, in the order of the catalog. */
    fun missing(planned: List<PlannedMuscle>): List<String> =
        all - planned.map { it.muscle }.toSet()

    /** Groups to filter by: only those that [used] contains, in the order of the catalog. */
    fun filterOptions(used: List<String>): List<String> = including(used).filter { it in used }

    /** Keeps imported or formerly typed groups selectable that are not part of the catalog. */
    fun including(used: List<String>): List<String> = (all + used).distinct()
}
