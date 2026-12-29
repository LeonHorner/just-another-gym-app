package at.leonhorner.justanothergymapp.data

import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.search.ExerciseFilter
import at.leonhorner.justanothergymapp.core.search.ExerciseSearch
import java.util.UUID

/** Searches with the muscle names of the app language and the equipment types of the catalog. */
fun ExerciseSearch.filter(
    exercises: List<Exercise>,
    query: String,
    isGerman: Boolean,
    variants: List<Variant> = emptyList(),
    filter: ExerciseFilter = ExerciseFilter(),
    excludedId: UUID? = null,
): List<Exercise> =
    filter(
        exercises = exercises,
        variants = variants,
        query = query,
        filter = filter,
        excludedId = excludedId,
        localizedMuscle = { AppFormatting.localizedMuscle(it, isGerman) },
        equipmentType = EquipmentCatalog::baseType,
    )
