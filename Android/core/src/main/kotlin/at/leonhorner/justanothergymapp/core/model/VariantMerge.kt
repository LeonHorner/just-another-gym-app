package at.leonhorner.justanothergymapp.core.model

import java.util.UUID

/**
 * Variants of an exercise that can stand for the same machine: they belong to single gyms, and they
 * have a gym or a logged workout. Unused variants of the library would only make the list longer.
 */
fun GymDataSnapshot.mergeCandidates(exerciseId: UUID): List<Variant> {
    val usedIds = sessions.flatMap { it.exercises }.map { it.variantId }.toSet()
    return variants.filter {
        it.exerciseId == exerciseId &&
            it.gymAvailability == GymAvailability.selectedGyms &&
            (it.gymIds.isNotEmpty() || it.id in usedIds)
    }
}

/** Number of workouts with one of the variants. */
fun GymDataSnapshot.workoutCount(variantIds: Set<UUID>): Int = sessions.count { session ->
    session.exercises.any { it.variantId in variantIds }
}

/** The one of [candidates] that was trained last, otherwise the first one. */
fun GymDataSnapshot.lastTrained(candidates: List<Variant>): Variant? =
    sessions
        .sortedByDescending { it.startedAt }
        .firstNotNullOfOrNull { session ->
            session.exercises.firstNotNullOfOrNull { exercise ->
                candidates.firstOrNull { it.id == exercise.variantId }
            }
        } ?: candidates.firstOrNull()

/**
 * The same data with the variants [ids] combined into [keptId], which stands for one machine
 * afterwards. It gets the gyms and logged sets of all of them, and what it has not set itself. Its
 * weight steps, base weight and plates stay. Different machine settings are kept line by line, so
 * that no note is lost.
 *
 * Returns `null` unless [ids] are at least two variants of one exercise with the same weight kind,
 * because sets of others are not comparable.
 */
fun GymDataSnapshot.mergingVariants(ids: Set<UUID>, keptId: UUID): GymDataSnapshot? {
    val merged = variants.filter { it.id in ids }
    val original = merged.firstOrNull { it.id == keptId } ?: return null
    if (merged.size < 2 || merged.size != ids.size) return null
    if (
        merged.any {
            it.exerciseId != original.exerciseId || it.weightKind != original.weightKind
        }
    ) {
        return null
    }

    var kept = original
    for (other in merged) {
        if (other.id == keptId) continue
        val lines = if (kept.settings.isEmpty()) emptyList() else kept.settings.split("\n")
        val newLines =
            other.settings.split("\n").filter { it.isNotEmpty() && it !in lines }.distinct()
        kept =
            kept.copy(
                gymIds = (kept.gymIds + other.gymIds).distinct(),
                gymAvailability =
                    if (other.gymAvailability == GymAvailability.allGyms) GymAvailability.allGyms
                    else kept.gymAvailability,
                name = kept.name ?: other.name,
                setup = kept.setup ?: other.setup,
                execution = kept.execution ?: other.execution,
                externalVideoURL = kept.externalVideoURL ?: other.externalVideoURL,
                settings = (lines + newLines).joinToString("\n"),
            )
    }
    if (kept.gymAvailability == GymAvailability.allGyms) kept = kept.copy(gymIds = emptyList())

    val removedIds = ids - keptId
    return copy(
        variants =
            variants.filterNot { it.id in removedIds }.map { if (it.id == keptId) kept else it },
        gyms =
            gyms.map { gym ->
                val assignments = gym.plateSetAssignments
                val own =
                    assignments.firstOrNull { it.variantId == keptId }
                        ?: assignments.firstOrNull { it.variantId in removedIds }
                gym.copy(
                    plateSetAssignments =
                        assignments.filterNot { it.variantId in ids } +
                            listOfNotNull(own?.copy(variantId = keptId))
                )
            },
        sessions =
            sessions.map { session ->
                session.copy(
                    exercises =
                        session.exercises.map {
                            if (it.variantId in removedIds) it.copy(variantId = keptId) else it
                        }
                )
            },
    )
}
