package at.leonhorner.justanothergymapp.data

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

    /** Keeps imported or formerly typed groups selectable that are not part of the catalog. */
    fun including(used: List<String>): List<String> = (all + used).distinct()
}
