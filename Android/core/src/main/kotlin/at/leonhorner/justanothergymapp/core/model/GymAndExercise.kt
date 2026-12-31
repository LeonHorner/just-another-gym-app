@file:UseSerializers(UuidSerializer::class)

package at.leonhorner.justanothergymapp.core.model

import java.util.UUID
import kotlin.math.max
import kotlinx.serialization.Serializable
import kotlinx.serialization.UseSerializers

/** A physical training location. */
@Serializable
data class Gym(
    val id: UUID = UUID.randomUUID(),
    val name: String,
    /** Unit of the equipment in this gym, or `null` to follow the default unit. */
    val weightUnit: WeightUnit? = null,
    val plateSets: List<PlateSet> = emptyList(),
    /** The plate set for variants without their own one. See [defaultPlateSet]. */
    val defaultPlateSetId: UUID? = null,
    val plateSetAssignments: List<PlateSetAssignment> = emptyList(),
    /**
     * Whether the user no longer trains here. It is not offered for new workouts, its data stays.
     */
    val isInactive: Boolean = false,
)

/** Abstract movement referenced by training plans, independent of a gym or machine. */
@Serializable
data class Exercise(
    val id: UUID = UUID.randomUUID(),
    val name: String,
    val primaryMuscles: List<String> = emptyList(),
    val secondaryMuscles: List<String> = emptyList(),
    val description: String = "",
    /**
     * Rest after a set in free workouts and plan entries without their own rest, or `null` for the
     * app default.
     */
    val defaultRestSeconds: Int? = null,
)

/** Whether a variant applies automatically to every gym or only to explicitly selected gyms. */
@Serializable
enum class GymAvailability(val rawValue: String) {
    /**
     * Available automatically in every existing and future gym (e.g., free weights, bodyweight).
     */
    allGyms("allGyms"),

    /** Available only in the gyms listed in `gymIds` (empty list = unassigned). */
    selectedGyms("selectedGyms"),
}

/** Concrete equipment execution of an exercise. History and progression belong to the variant. */
@Serializable
data class Variant(
    val id: UUID = UUID.randomUUID(),
    val exerciseId: UUID,
    val gymAvailability: GymAvailability = GymAvailability.selectedGyms,
    val gymIds: List<UUID> = emptyList(),
    val equipment: String,
    val weightKind: WeightKind = WeightKind.absolute,
    val weightStep: Double? = null,
    val baseWeight: Double? = null,
    val availableWeights: List<Double>? = null,
    val settings: String = "",
    val externalVideoURL: String? = null,
    /** The user's own setup text, or `null` to show the text of the matching standard exercise. */
    val setup: String? = null,
    /**
     * The user's own execution text, or `null` to show the text of the matching standard exercise.
     */
    val execution: String? = null,
    /** Where plates are loaded, or `null` without the plate calculator. */
    val plateLoading: PlateLoading? = null,
    /** What the user calls the device, or `null` to show the equipment. */
    val name: String? = null,
) {
    data class MachineLoadBreakdown(
        val kind: Kind,
        val value: Double,
        val baseWeight: Double,
    ) {
        enum class Kind {
            /** Assisted machine setting: `baseWeight + loggedAssistance`. */
            assistedMachineSetting,

            /**
             * Plates or stack load to add beyond `baseWeight`: `max(0, loggedTotal - baseWeight)`.
             */
            additionalPlates,

            /** Combined external load including `baseWeight`: `baseWeight + loggedAdded`. */
            totalAddedWithBase,
        }
    }

    /** Normalized positive base weight, or `null` when unset/non-positive/non-finite. */
    val normalizedBaseWeight: Double?
        get() = normalizeBaseWeight(baseWeight)

    /** Sorted unique available weights, or `null` when empty. */
    val normalizedAvailableWeights: List<Double>?
        get() = WeightMath.sortedUnique(availableWeights)

    /**
     * Computes the derived machine/plate setting from a logged net weight when [baseWeight] is
     * configured.
     */
    fun machineLoadBreakdown(forLoggedWeight: Double?): MachineLoadBreakdown? {
        if (weightKind == WeightKind.bodyweight) return null
        val base = normalizeBaseWeight(baseWeight) ?: return null
        val logged = forLoggedWeight ?: return null
        if (!logged.isFinite()) return null

        val magnitude = max(0.0, logged)
        return when (weightKind) {
            WeightKind.assisted ->
                MachineLoadBreakdown(
                    kind = MachineLoadBreakdown.Kind.assistedMachineSetting,
                    value = WeightMath.normalized(base + magnitude),
                    baseWeight = base,
                )
            WeightKind.absolute ->
                MachineLoadBreakdown(
                    kind = MachineLoadBreakdown.Kind.additionalPlates,
                    value = WeightMath.normalized(max(0.0, magnitude - base)),
                    baseWeight = base,
                )
            WeightKind.added ->
                MachineLoadBreakdown(
                    kind = MachineLoadBreakdown.Kind.totalAddedWithBase,
                    value = WeightMath.normalized(base + magnitude),
                    baseWeight = base,
                )
            WeightKind.bodyweight -> null
        }
    }

    /**
     * Returns whether this variant is available when training in [gymId] (`null` = no gym
     * selected).
     */
    fun isAvailable(inGymId: UUID?): Boolean {
        if (inGymId == null) return true
        return gymAvailability == GymAvailability.allGyms || gymIds.contains(inGymId)
    }

    /**
     * Returns a copy with normalized name and `baseWeight`, sorted unique `availableWeights` and a
     * reference video link that is a web address or `null`.
     */
    fun normalized(): Variant =
        copy(
            baseWeight = normalizeBaseWeight(baseWeight),
            availableWeights = WeightMath.sortedUnique(availableWeights),
            externalVideoURL = ReferenceVideoLink.url(externalVideoURL),
            name = name?.trim()?.ifEmpty { null },
        )

    companion object {
        internal fun normalizeBaseWeight(raw: Double?): Double? {
            if (raw == null || !raw.isFinite() || raw <= 0.0) return null
            return WeightMath.normalized(raw)
        }
    }
}

/** Resolves which variants apply to an exercise in a given gym context. */
object VariantResolver {
    /**
     * Returns all variants of [exerciseId] available in [gymId] (all variants when `gymId ==
     * null`).
     */
    fun matchingVariants(
        exerciseId: UUID,
        gymId: UUID?,
        variants: List<Variant>,
    ): List<Variant> = variants.filter { it.exerciseId == exerciseId && it.isAvailable(gymId) }

    /**
     * Variant to preselect for [exerciseId]: the last one trained on [trainingDayId], otherwise the
     * last one trained at all, otherwise a variant assigned to [gymId], otherwise the first match.
     */
    fun preferredVariant(
        exerciseId: UUID,
        gymId: UUID?,
        trainingDayId: UUID?,
        variants: List<Variant>,
        sessions: List<WorkoutSession>,
    ): Variant? {
        val matching = matchingVariants(exerciseId, gymId, variants)
        if (matching.size <= 1) return matching.firstOrNull()

        val matchingIds = matching.map { it.id }.toSet()
        val uses = sessions.mapNotNull { session ->
            session.exercises
                .lastOrNull { it.variantId in matchingIds && it.sets.isNotEmpty() }
                ?.let { session to it.variantId }
        }
        val sameDayUses = uses.filter { (session, _) ->
            trainingDayId != null && session.trainingDayId == trainingDayId
        }
        val lastUse = sameDayUses.ifEmpty { uses }.maxByOrNull { (session, _) -> session.startedAt }
        if (lastUse != null) return matching.first { it.id == lastUse.second }
        return matching.firstOrNull {
            gymId != null && it.gymAvailability == GymAvailability.selectedGyms
        } ?: matching.first()
    }

    /**
     * Returns variants of [exerciseId] that are *not* yet available in [gymId], so the UI can offer
     * adoption.
     */
    fun adoptableVariants(
        exerciseId: UUID,
        forGymId: UUID,
        variants: List<Variant>,
    ): List<Variant> = variants.filter { it.exerciseId == exerciseId && !it.isAvailable(forGymId) }
}
