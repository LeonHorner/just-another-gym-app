package at.leonhorner.justanothergymapp.data

import at.leonhorner.justanothergymapp.core.export.BackupCodec
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.Gym
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.SkippedTrainingDay
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.newest
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import java.time.Instant
import java.util.UUID
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

data class GymStoreState(
    val snapshot: GymDataSnapshot = GymDataSnapshot(),
    val localMediaByVariant: Map<UUID, List<String>> = emptyMap(),
    val showRIRColumn: Boolean = false,
    val lastSelectedGymId: UUID? = null,
    val activePlanId: UUID? = null,
    val hasRequestedNotificationPermission: Boolean = false,
    val dataResetCount: Int = 0,
    val lastError: String? = null,
) {
    val activePlan: Plan?
        get() = activePlanId?.let { id -> snapshot.plans.firstOrNull { it.id == id } }
            ?: snapshot.plans.firstOrNull()

    val weightUnit: WeightUnit
        get() = snapshot.weightUnit

    /** Localized equipment that tells the variants of an exercise apart, or `null` without a variant. */
    fun variantLabel(id: UUID?, isGerman: Boolean = AppFormatting.isGermanLocale()): String? =
        snapshot.variants.firstOrNull { it.id == id }?.equipment
            ?.takeIf { it.isNotBlank() }
            ?.let { AppFormatting.localizedEquipment(it, isGerman) }

    val isEmptyFirstLaunch: Boolean
        get() = snapshot.plans.isEmpty() && snapshot.sessions.isEmpty()
}

/**
 * Central state store mediating between Jetpack Compose UI, atomic JSON storage,
 * and the pure Kotlin `core` domain engine.
 */
class GymStore(
    private val storage: GymLocalStorage,
    val mediaStorage: LocalMediaStorage,
    val now: () -> Instant = { Instant.now() },
) {
    private val _state = MutableStateFlow(GymStoreState())
    val state: StateFlow<GymStoreState> = _state.asStateFlow()

    init {
        reload()
    }

    fun reload() {
        try {
            val snapshot = storage.loadSnapshot()
            val meta = storage.loadMeta()
            val mediaMap = meta.localMediaByVariant.mapNotNull { (key, files) ->
                try {
                    UUID.fromString(key) to files
                } catch (_: Exception) {
                    null
                }
            }.toMap()
            _state.value = _state.value.copy(
                snapshot = snapshot,
                localMediaByVariant = mediaMap,
                showRIRColumn = meta.showRIRColumn,
                lastSelectedGymId = meta.lastSelectedGymId?.let(::parseUuidOrNull),
                activePlanId = meta.activePlanId?.let(::parseUuidOrNull),
                hasRequestedNotificationPermission = meta.hasRequestedNotificationPermission,
                lastError = null,
            )
        } catch (e: Exception) {
            _state.value = _state.value.copy(lastError = e.message ?: "Failed to load local data.")
        }
    }

    fun clearError() {
        _state.value = _state.value.copy(lastError = null)
    }

    // MARK: - Settings

    fun setWeightUnit(unit: WeightUnit) {
        updateState { current ->
            current.copy(snapshot = current.snapshot.copy(weightUnit = unit))
        }
    }

    fun setShowRIRColumn(show: Boolean) {
        updateState { current -> current.copy(showRIRColumn = show) }
    }

    fun setLastSelectedGym(gymId: UUID?) {
        updateState { current -> current.copy(lastSelectedGymId = gymId) }
    }

    fun setActivePlan(planId: UUID?) {
        updateState { current -> current.copy(activePlanId = planId) }
    }

    fun markNotificationPermissionRequested() {
        updateState { current -> current.copy(hasRequestedNotificationPermission = true) }
    }

    // MARK: - Gyms

    fun addGym(name: String, selectAsCurrent: Boolean = true): Gym? {
        val trimmed = name.trim()
        if (trimmed.isEmpty()) return null
        val gym = Gym(name = trimmed)
        updateState { current ->
            current.copy(
                snapshot = current.snapshot.copy(gyms = current.snapshot.gyms + gym),
                lastSelectedGymId = if (selectAsCurrent) gym.id else current.lastSelectedGymId,
            )
        }
        return gym
    }

    fun renameGym(id: UUID, newName: String) {
        val trimmed = newName.trim()
        if (trimmed.isEmpty()) return
        updateState { current ->
            val updatedGyms = current.snapshot.gyms.map { if (it.id == id) it.copy(name = trimmed) else it }
            current.copy(snapshot = current.snapshot.copy(gyms = updatedGyms))
        }
    }

    fun deleteGym(id: UUID) {
        updateState { current ->
            val updatedGyms = current.snapshot.gyms.filterNot { it.id == id }
            val updatedVariants = current.snapshot.variants.map { variant ->
                if (id in variant.gymIds) variant.copy(gymIds = variant.gymIds.filterNot { it == id }) else variant
            }
            current.copy(
                snapshot = current.snapshot.copy(gyms = updatedGyms, variants = updatedVariants),
                lastSelectedGymId = if (current.lastSelectedGymId == id) null else current.lastSelectedGymId,
            )
        }
    }

    // MARK: - Exercises & Variants

    fun saveExercise(exercise: Exercise): Exercise {
        updateState { current ->
            val existing = current.snapshot.exercises
            val updated = if (existing.any { it.id == exercise.id }) {
                existing.map { if (it.id == exercise.id) exercise else it }
            } else {
                existing + exercise
            }
            current.copy(snapshot = current.snapshot.copy(exercises = updated))
        }
        return exercise
    }

    fun deleteExercise(id: UUID) {
        updateState { current ->
            val removedVariantIds = current.snapshot.variants.filter { it.exerciseId == id }.map { it.id }.toSet()
            removedVariantIds.forEach { variantId ->
                current.localMediaByVariant[variantId].orEmpty().forEach { mediaStorage.delete(it) }
            }
            current.copy(
                snapshot = current.snapshot.copy(
                    exercises = current.snapshot.exercises.filterNot { it.id == id },
                    variants = current.snapshot.variants.filterNot { it.exerciseId == id },
                ),
                localMediaByVariant = current.localMediaByVariant.filterKeys { it !in removedVariantIds },
            )
        }
    }

    fun saveVariant(variant: Variant, localMediaFilenames: List<String>? = null): Variant {
        val normalized = variant.normalized()
        updateState { current ->
            val existing = current.snapshot.variants
            val updated = if (existing.any { it.id == normalized.id }) {
                existing.map { if (it.id == normalized.id) normalized else it }
            } else {
                existing + normalized
            }
            val updatedMedia = if (localMediaFilenames != null) {
                current.localMediaByVariant + (normalized.id to localMediaFilenames)
            } else {
                current.localMediaByVariant
            }
            current.copy(
                snapshot = current.snapshot.copy(variants = updated),
                localMediaByVariant = updatedMedia,
            )
        }
        return normalized
    }

    fun adoptVariant(variantId: UUID, gymId: UUID) {
        updateState { current ->
            val updated = current.snapshot.variants.map { variant ->
                if (variant.id == variantId &&
                    variant.gymAvailability != GymAvailability.allGyms &&
                    gymId !in variant.gymIds
                ) {
                    variant.copy(gymIds = variant.gymIds + gymId)
                } else {
                    variant
                }
            }
            current.copy(snapshot = current.snapshot.copy(variants = updated))
        }
    }

    fun removeVariantFromGym(variantId: UUID, gymId: UUID) {
        updateState { current ->
            val updated = current.snapshot.variants.map { variant ->
                if (variant.id == variantId && gymId in variant.gymIds) {
                    variant.copy(gymIds = variant.gymIds.filterNot { it == gymId })
                } else {
                    variant
                }
            }
            current.copy(snapshot = current.snapshot.copy(variants = updated))
        }
    }

    fun deleteVariant(id: UUID) {
        updateState { current ->
            current.localMediaByVariant[id].orEmpty().forEach { mediaStorage.delete(it) }
            current.copy(
                snapshot = current.snapshot.copy(variants = current.snapshot.variants.filterNot { it.id == id }),
                localMediaByVariant = current.localMediaByVariant - id,
            )
        }
    }

    fun importStarterExercises(useGerman: Boolean): Int {
        val (seedExercises, seedVariants) = StarterExerciseLibrary.makeSeedData(useGerman)
        val existingNames = _state.value.snapshot.exercises.map { it.name.lowercase() }.toSet()
        val addedExercises = seedExercises.filter { it.name.lowercase() !in existingNames }
        if (addedExercises.isEmpty()) return 0
        val addedIds = addedExercises.map { it.id }.toSet()
        val addedVariants = seedVariants.filter { it.exerciseId in addedIds }

        updateState { current ->
            current.copy(
                snapshot = current.snapshot.copy(
                    exercises = current.snapshot.exercises + addedExercises,
                    variants = current.snapshot.variants + addedVariants,
                ),
            )
        }
        return addedExercises.size
    }

    // MARK: - Plans & Versions

    fun createPlan(name: String, initialVersion: PlanVersion): Plan {
        val plan = Plan(name = name.trim(), versions = listOf(initialVersion))
        updateState { current ->
            current.copy(
                snapshot = current.snapshot.copy(plans = current.snapshot.plans + plan),
                activePlanId = current.activePlanId ?: plan.id,
            )
        }
        return plan
    }

    fun appendPlanVersion(version: PlanVersion, planId: UUID, newName: String? = null) {
        updateState { current ->
            val updatedPlans = current.snapshot.plans.map { plan ->
                if (plan.id == planId) {
                    val resolvedName = newName?.trim()?.takeIf { it.isNotEmpty() } ?: plan.name
                    plan.copy(name = resolvedName, versions = plan.versions + version)
                } else {
                    plan
                }
            }
            current.copy(snapshot = current.snapshot.copy(plans = updatedPlans))
        }
    }

    /** Leaves the day out of the current cycle without logging a session. */
    fun skipTrainingDay(dayId: UUID, planId: UUID) {
        val skip = SkippedTrainingDay(trainingDayId = dayId, skippedAt = now())
        updatePlan(planId) { it.copy(skippedDays = it.skippedDays + skip) }
    }

    fun undoSkippedDay(skipId: UUID, planId: UUID) {
        updatePlan(planId) { plan -> plan.copy(skippedDays = plan.skippedDays.filterNot { it.id == skipId }) }
    }

    private fun updatePlan(id: UUID, change: (Plan) -> Plan) {
        updateState { current ->
            val plans = current.snapshot.plans.map { if (it.id == id) change(it) else it }
            current.copy(snapshot = current.snapshot.copy(plans = plans))
        }
    }

    fun deletePlan(id: UUID) {
        updateState { current ->
            val remaining = current.snapshot.plans.filterNot { it.id == id }
            current.copy(
                snapshot = current.snapshot.copy(plans = remaining),
                activePlanId = if (current.activePlanId == id) remaining.firstOrNull()?.id else current.activePlanId,
            )
        }
    }

    fun deleteAllPlans() {
        updateState { current ->
            current.copy(
                snapshot = current.snapshot.copy(plans = emptyList()),
                activePlanId = null,
            )
        }
    }

    // MARK: - Sessions

    fun saveSession(session: WorkoutSession) {
        updateState { current ->
            val existing = current.snapshot.sessions
            val updated = if (existing.any { it.id == session.id }) {
                existing.map { if (it.id == session.id) session else it }
            } else {
                existing + session
            }
            current.copy(snapshot = current.snapshot.copy(sessions = updated))
        }
    }

    fun deleteSession(id: UUID) {
        updateState { current ->
            current.copy(snapshot = current.snapshot.copy(sessions = current.snapshot.sessions.filterNot { it.id == id }))
        }
    }

    fun deleteAllSessions() {
        updateState { current ->
            current.copy(snapshot = current.snapshot.copy(sessions = emptyList()))
        }
    }

    /** Permanently deletes all training data and local variant media on this device. */
    fun deleteAllData() {
        mediaStorage.deleteAll()
        updateState { current ->
            GymStoreState(
                snapshot = GymDataSnapshot(weightUnit = current.snapshot.weightUnit),
                dataResetCount = current.dataResetCount + 1,
            )
        }
    }

    // MARK: - Backup & Import

    fun exportBackupJson(): String = BackupCodec.export(_state.value.snapshot, exportedAt = now(), prettyPrinted = true)

    /** Merges incoming data strictly by UUID, never overwriting existing entries by name. */
    fun mergeImportedSnapshot(incoming: GymDataSnapshot) {
        updateState { current ->
            val existing = current.snapshot
            val gymIds = existing.gyms.map { it.id }.toSet()
            val exIds = existing.exercises.map { it.id }.toSet()
            val varIds = existing.variants.map { it.id }.toSet()
            val planIds = existing.plans.map { it.id }.toSet()
            val sessionIds = existing.sessions.map { it.id }.toSet()

            val mergedPlans = existing.plans + incoming.plans.filter { it.id !in planIds }
            val merged = existing.copy(
                gyms = existing.gyms + incoming.gyms.filter { it.id !in gymIds },
                exercises = existing.exercises + incoming.exercises.filter { it.id !in exIds },
                variants = existing.variants + incoming.variants.filter { it.id !in varIds }.map { it.normalized() },
                plans = mergedPlans,
                sessions = existing.sessions + incoming.sessions.filter { it.id !in sessionIds },
            )
            current.copy(
                snapshot = merged,
                activePlanId = current.activePlanId ?: mergedPlans.newest?.id,
            )
        }
    }

    private fun updateState(transform: (GymStoreState) -> GymStoreState) {
        val next = transform(_state.value)
        try {
            storage.saveSnapshot(next.snapshot, now = now())
            storage.saveMeta(
                GymLocalMeta(
                    showRIRColumn = next.showRIRColumn,
                    lastSelectedGymId = next.lastSelectedGymId?.toString(),
                    activePlanId = next.activePlanId?.toString(),
                    hasRequestedNotificationPermission = next.hasRequestedNotificationPermission,
                    localMediaByVariant = next.localMediaByVariant.mapKeys { it.key.toString() },
                ),
            )
            _state.value = next.copy(lastError = null)
        } catch (e: Exception) {
            _state.value = _state.value.copy(lastError = e.message ?: "Failed to save local data.")
        }
    }

    private fun parseUuidOrNull(raw: String): UUID? = try {
        UUID.fromString(raw)
    } catch (_: Exception) {
        null
    }
}
