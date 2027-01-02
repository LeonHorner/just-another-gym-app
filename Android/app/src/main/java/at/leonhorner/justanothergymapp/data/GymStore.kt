package at.leonhorner.justanothergymapp.data

import at.leonhorner.justanothergymapp.core.export.BackupCodec
import at.leonhorner.justanothergymapp.core.export.BackupMergePreview
import at.leonhorner.justanothergymapp.core.export.MediaBackupFile
import at.leonhorner.justanothergymapp.core.model.BodyWeightEntry
import at.leonhorner.justanothergymapp.core.model.Exercise
import at.leonhorner.justanothergymapp.core.model.ExerciseInstructions
import at.leonhorner.justanothergymapp.core.model.Gym
import at.leonhorner.justanothergymapp.core.model.GymAvailability
import at.leonhorner.justanothergymapp.core.model.GymDataSnapshot
import at.leonhorner.justanothergymapp.core.model.Plan
import at.leonhorner.justanothergymapp.core.model.PlanUpdate
import at.leonhorner.justanothergymapp.core.model.PlanVersion
import at.leonhorner.justanothergymapp.core.model.PlannedWorkout
import at.leonhorner.justanothergymapp.core.model.SkippedTrainingDay
import at.leonhorner.justanothergymapp.core.model.StandardExerciseCatalog
import at.leonhorner.justanothergymapp.core.model.Variant
import at.leonhorner.justanothergymapp.core.model.WeightUnit
import at.leonhorner.justanothergymapp.core.model.WorkoutLayoutEntry
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.adaptingWeightUnitTo
import at.leonhorner.justanothergymapp.core.model.mergingVariants
import at.leonhorner.justanothergymapp.core.model.newest
import at.leonhorner.justanothergymapp.core.progression.ProgressionOptions
import java.io.File
import java.time.Instant
import java.util.UUID
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

data class GymStoreState(
    val snapshot: GymDataSnapshot = GymDataSnapshot(),
    val localMediaByVariant: Map<UUID, List<String>> = emptyMap(),
    /** Each is one of the files in [localMediaByVariant]. */
    val mainImageByVariant: Map<UUID, MainImage> = emptyMap(),
    val workoutColumn: WorkoutColumn = WorkoutColumn.None,
    /** Without suggestions, sets start with the values of the last session. */
    val suggestsWeights: Boolean = true,
    /** How the suggestions are made while they are on. */
    val progressionOptions: ProgressionOptions = ProgressionOptions(),
    val lastSelectedGymId: UUID? = null,
    val activePlanId: UUID? = null,
    val hasRequestedNotificationPermission: Boolean = false,
    val dataResetCount: Int = 0,
    val offeredStandardExerciseIds: Set<UUID> = emptySet(),
    val lastError: String? = null,
    /** Arrangements of the last workouts, oldest first. */
    val recentWorkoutLayouts: List<RecentWorkoutLayout> = emptyList(),
    /** Variants that the statistics always show, in the order in which they were pinned. */
    val pinnedVariantIds: List<UUID> = emptyList(),
    /**
     * Why the stored data could not be read, or `null`. While it is set, the state is empty and
     * nothing is saved, because saving would replace the stored data.
     */
    val loadFailure: String? = null,
) {
    val activePlan: Plan?
        get() =
            activePlanId?.let { id -> snapshot.plans.firstOrNull { it.id == id } }
                ?: snapshot.plans.firstOrNull()

    /** Default unit. Workouts at a gym use the unit of the gym, see `weightUnitForGym`. */
    val weightUnit: WeightUnit
        get() = snapshot.weightUnit

    /**
     * Name or equipment that tells the variants of an exercise apart, or `null` without a variant.
     */
    fun variantLabel(id: UUID?, isGerman: Boolean = AppFormatting.isGermanLocale()): String? =
        snapshot.variants
            .firstOrNull { it.id == id }
            ?.let { AppFormatting.variantName(it, isGerman) }
            ?.takeIf { it.isNotBlank() }

    val isEmptyFirstLaunch: Boolean
        get() =
            snapshot.plans.isEmpty() &&
                snapshot.sessions.isEmpty() &&
                snapshot.plannedWorkouts.isEmpty()
}

/** A change of the user that other parts of the app can follow. Imported data is not reported. */
sealed interface GymStoreChange {
    data class SessionSaved(val id: UUID, val isNew: Boolean) : GymStoreChange

    data class SessionDeleted(val id: UUID) : GymStoreChange

    data class BodyWeightSaved(val id: UUID, val isNew: Boolean) : GymStoreChange

    data class BodyWeightDeleted(val id: UUID) : GymStoreChange

    data object AllSessionsDeleted : GymStoreChange

    data object AllDataDeleted : GymStoreChange
}

/**
 * Central state store mediating between Jetpack Compose UI, atomic JSON storage, and the pure
 * Kotlin `core` domain engine.
 */
class GymStore(
    private val storage: GymLocalStorage,
    val mediaStorage: LocalMediaStorage,
    val now: () -> Instant = { Instant.now() },
    private val standardExercises: StandardExerciseCatalog = StandardExerciseCatalog.bundled,
) {
    private val _state = MutableStateFlow(GymStoreState())
    val state: StateFlow<GymStoreState> = _state.asStateFlow()

    /** Called on every change by the user, after it was saved. */
    var onChange: ((GymStoreChange) -> Unit)? = null

    init {
        reload()
    }

    fun reload() {
        try {
            val snapshot = storage.loadSnapshot()
            val meta = storage.loadMeta()
            val mediaMap =
                meta.localMediaByVariant
                    .mapNotNull { (key, files) ->
                        try {
                            UUID.fromString(key) to files
                        } catch (_: Exception) {
                            null
                        }
                    }
                    .toMap()
            _state.value =
                _state.value.copy(
                    snapshot = snapshot,
                    localMediaByVariant = mediaMap,
                    mainImageByVariant =
                        meta.mainImageByVariant.entries
                            .mapNotNull { (key, image) ->
                                parseUuidOrNull(key)?.let { it to image }
                            }
                            .filter { (id, image) -> image.filename in mediaMap[id].orEmpty() }
                            .toMap(),
                    workoutColumn =
                        WorkoutColumn.fromStored(meta.workoutColumn, meta.showRIRColumn),
                    suggestsWeights = meta.suggestsWeights,
                    progressionOptions = ProgressionOptions(meta.startsAtBestSet),
                    lastSelectedGymId = meta.lastSelectedGymId?.let(::parseUuidOrNull),
                    activePlanId = meta.activePlanId?.let(::parseUuidOrNull),
                    hasRequestedNotificationPermission = meta.hasRequestedNotificationPermission,
                    offeredStandardExerciseIds =
                        meta.offeredStandardExerciseIds.mapNotNull(::parseUuidOrNull).toSet(),
                    recentWorkoutLayouts = meta.recentWorkoutLayouts,
                    pinnedVariantIds = meta.pinnedVariantIds.mapNotNull(::parseUuidOrNull),
                    lastError = null,
                    loadFailure = null,
                )
        } catch (e: Exception) {
            _state.value =
                _state.value.copy(loadFailure = e.message ?: "Failed to load local data.")
        }
    }

    /** The stored data as it is on the device while it cannot be read, to hand out a copy of it. */
    val unreadableDataFile: File?
        get() = storage.snapshotFile.takeIf { _state.value.loadFailure != null && it.exists() }

    /**
     * Starts with empty data after the stored data could not be read. The unreadable file is moved
     * aside instead of deleted. Settings stay, and the standard exercises can be added again.
     */
    fun startWithEmptyData() {
        if (_state.value.loadFailure == null) return
        if (!storage.setUnreadableSnapshotAside(now())) return
        reload()
        updateState { current ->
            current.copy(
                lastSelectedGymId = null,
                activePlanId = null,
                offeredStandardExerciseIds = emptySet(),
                recentWorkoutLayouts = emptyList(),
                dataResetCount = current.dataResetCount + 1,
            )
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

    fun setPinned(isPinned: Boolean, variantId: UUID) {
        updateState { current ->
            val others = current.pinnedVariantIds - variantId
            current.copy(pinnedVariantIds = if (isPinned) others + variantId else others)
        }
    }

    fun setSuggestsWeights(suggests: Boolean) {
        updateState { current -> current.copy(suggestsWeights = suggests) }
    }

    fun setStartsAtBestSet(starts: Boolean) {
        updateState { current ->
            current.copy(
                progressionOptions = current.progressionOptions.copy(startsAtBestSet = starts)
            )
        }
    }

    fun setWorkoutColumn(column: WorkoutColumn) {
        updateState { current -> current.copy(workoutColumn = column) }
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
            val updatedGyms =
                current.snapshot.gyms.map { if (it.id == id) it.copy(name = trimmed) else it }
            current.copy(snapshot = current.snapshot.copy(gyms = updatedGyms))
        }
    }

    /** Sets the unit of the gym, or lets it follow the default unit with null. */
    fun setGymWeightUnit(id: UUID, unit: WeightUnit?) {
        updateState { current ->
            val updatedGyms =
                current.snapshot.gyms.map { if (it.id == id) it.copy(weightUnit = unit) else it }
            current.copy(snapshot = current.snapshot.copy(gyms = updatedGyms))
        }
    }

    /**
     * Marks the gym as inactive, so that it is not offered for new workouts, or as active again. An
     * inactive gym cannot stay selected for the next workout.
     */
    fun setGymInactive(id: UUID, isInactive: Boolean) {
        updateState { current ->
            val updatedGyms =
                current.snapshot.gyms.map {
                    if (it.id == id) it.copy(isInactive = isInactive) else it
                }
            current.copy(
                snapshot = current.snapshot.copy(gyms = updatedGyms),
                lastSelectedGymId = current.lastSelectedGymId.takeUnless { isInactive && it == id },
            )
        }
    }

    /** Changes the plate sets of the gym or which variant uses them. */
    fun updateGym(id: UUID, change: (Gym) -> Gym) {
        updateState { current ->
            val updatedGyms = current.snapshot.gyms.map { if (it.id == id) change(it) else it }
            current.copy(snapshot = current.snapshot.copy(gyms = updatedGyms))
        }
    }

    fun deleteGym(id: UUID) {
        updateState { current ->
            val updatedGyms = current.snapshot.gyms.filterNot { it.id == id }
            val updatedVariants =
                current.snapshot.variants.map { variant ->
                    if (id in variant.gymIds)
                        variant.copy(gymIds = variant.gymIds.filterNot { it == id })
                    else variant
                }
            current.copy(
                snapshot =
                    current.snapshot.copy(
                        gyms = updatedGyms,
                        variants = updatedVariants,
                        plannedWorkouts =
                            current.snapshot.plannedWorkouts.map {
                                if (it.gymId == id) it.copy(gymId = null) else it
                            },
                    ),
                lastSelectedGymId =
                    if (current.lastSelectedGymId == id) null else current.lastSelectedGymId,
            )
        }
    }

    // MARK: - Exercises & Variants

    fun saveExercise(exercise: Exercise): Exercise {
        updateState { current ->
            val existing = current.snapshot.exercises
            val updated =
                if (existing.any { it.id == exercise.id }) {
                    existing.map { if (it.id == exercise.id) exercise else it }
                } else {
                    existing + exercise
                }
            current.copy(snapshot = current.snapshot.copy(exercises = updated))
        }
        return exercise
    }

    fun deleteExercise(id: UUID) {
        val removedVariantIds =
            _state.value.snapshot.variants.filter { it.exerciseId == id }.map { it.id }.toSet()
        val media = removedVariantIds.flatMap { _state.value.localMediaByVariant[it].orEmpty() }
        val isStored = updateState { current ->
            current.copy(
                snapshot =
                    current.snapshot.copy(
                        exercises = current.snapshot.exercises.filterNot { it.id == id },
                        variants = current.snapshot.variants.filterNot { it.exerciseId == id },
                        gyms = current.snapshot.gyms.withoutPlatesOf(removedVariantIds),
                    ),
                localMediaByVariant =
                    current.localMediaByVariant.filterKeys { it !in removedVariantIds },
                mainImageByVariant = current.mainImageByVariant - removedVariantIds,
            )
        }
        if (isStored) media.forEach(mediaStorage::delete)
    }

    /** Without [localMediaFilenames] the photos, videos and main image of the variant stay. */
    fun saveVariant(
        variant: Variant,
        localMediaFilenames: List<String>? = null,
        mainImage: MainImage? = null,
    ): Variant {
        val normalized = variant.normalized()
        storeVariant(normalized, localMediaFilenames, mainImage)
        return normalized
    }

    /**
     * Stores an edited variant and returns it, or `null` when that failed. Afterwards the files that
     * the stored data does not refer to are deleted: those removed in the edit, or those added in it
     * when storing failed.
     */
    fun saveVariant(variant: Variant, attachments: AttachmentDraft): Variant? {
        val normalized = variant.normalized()
        val isStored = storeVariant(normalized, attachments.current, attachments.mainImage)
        val obsolete =
            if (isStored) attachments.obsoleteAfterSaving else attachments.obsoleteAfterDiscarding
        obsolete.forEach(mediaStorage::delete)
        return normalized.takeIf { isStored }
    }

    private fun storeVariant(
        normalized: Variant,
        localMediaFilenames: List<String>?,
        mainImage: MainImage?,
    ): Boolean =
        updateState { current ->
            val existing = current.snapshot.variants
            val updated =
                if (existing.any { it.id == normalized.id }) {
                    existing.map { if (it.id == normalized.id) normalized else it }
                } else {
                    existing + normalized
                }
            val updatedMedia =
                if (localMediaFilenames != null) {
                    current.localMediaByVariant + (normalized.id to localMediaFilenames)
                } else {
                    current.localMediaByVariant
                }
            current.copy(
                snapshot = current.snapshot.copy(variants = updated),
                localMediaByVariant = updatedMedia,
                mainImageByVariant =
                    if (localMediaFilenames != null) {
                        current.mainImageByVariant.with(normalized.id, mainImage)
                    } else {
                        current.mainImageByVariant
                    },
            )
        }

    /** Changes only the machine settings of a variant, for example during a workout. */
    fun saveSettings(variantId: UUID, settings: String) {
        val variant = state.value.snapshot.variants.firstOrNull { it.id == variantId } ?: return
        saveVariant(variant.copy(settings = settings.trim()))
    }

    fun adoptVariant(variantId: UUID, gymId: UUID) {
        updateState { current ->
            val updated =
                current.snapshot.variants.map { variant ->
                    if (
                        variant.id == variantId &&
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
            val updated =
                current.snapshot.variants.map { variant ->
                    if (variant.id == variantId && gymId in variant.gymIds) {
                        variant.copy(gymIds = variant.gymIds.filterNot { it == gymId })
                    } else {
                        variant
                    }
                }
            current.copy(snapshot = current.snapshot.copy(variants = updated))
        }
    }

    /**
     * Combines variants of one machine into [keptId], see [mergingVariants]. A blank [name] keeps
     * the name that results from them. Returns false when nothing was changed.
     */
    fun mergeVariants(ids: Set<UUID>, keptId: UUID, name: String): Boolean {
        val merged = _state.value.snapshot.mergingVariants(ids, keptId) ?: return false
        updateState { current ->
            val media = current.localMediaByVariant
            val orderedIds = listOf(keptId) + (ids - keptId)
            val filenames = orderedIds.flatMap { media[it].orEmpty() }
            val mainImage = orderedIds.firstNotNullOfOrNull { current.mainImageByVariant[it] }
            current.copy(
                snapshot =
                    merged.copy(
                        variants =
                            merged.variants.map {
                                if (it.id == keptId && name.isNotBlank()) {
                                    it.copy(name = name.trim())
                                } else {
                                    it
                                }
                            }
                    ),
                localMediaByVariant =
                    (media - ids).let {
                        if (filenames.isEmpty()) it else it + (keptId to filenames)
                    },
                mainImageByVariant = (current.mainImageByVariant - ids).with(keptId, mainImage),
                pinnedVariantIds =
                    current.pinnedVariantIds.map { if (it in ids) keptId else it }.distinct(),
            )
        }
        return _state.value.lastError == null
    }

    fun deleteVariant(id: UUID) {
        val media = _state.value.localMediaByVariant[id].orEmpty()
        val isStored = updateState { current ->
            current.copy(
                snapshot =
                    current.snapshot.copy(
                        variants = current.snapshot.variants.filterNot { it.id == id },
                        gyms = current.snapshot.gyms.withoutPlatesOf(setOf(id)),
                    ),
                localMediaByVariant = current.localMediaByVariant - id,
                mainImageByVariant = current.mainImageByVariant - id,
            )
        }
        if (isStored) media.forEach(mediaStorage::delete)
    }

    /**
     * Adds the standard exercises that this library has never been offered. Exercises the user
     * deleted do not come back, and own exercises with the same name are not duplicated. Returns
     * the added count.
     */
    fun addStandardExercises(useGerman: Boolean): Int {
        val current = _state.value
        if (current.loadFailure != null) return 0
        val offeredIds = standardExercises.exercises.map { it.id }.toSet()
        if (current.offeredStandardExerciseIds.containsAll(offeredIds)) return 0

        val missing =
            standardExercises.missingEntries(current.snapshot, current.offeredStandardExerciseIds)
        updateState { state ->
            state.copy(
                snapshot =
                    state.snapshot.copy(
                        exercises =
                            state.snapshot.exercises + missing.map { it.exercise(useGerman) },
                        variants =
                            state.snapshot.variants +
                                missing.flatMap { entry ->
                                    entry.variants.map { it.variant(entry.id) }
                                },
                    ),
                offeredStandardExerciseIds = state.offeredStandardExerciseIds + offeredIds,
            )
        }
        return missing.size
    }

    /**
     * Switches the standard exercises to the app language. Names and descriptions the user changed
     * stay.
     */
    fun localizeStandardExercises(useGerman: Boolean) {
        val current = _state.value
        if (current.loadFailure != null) return
        val localized =
            current.snapshot.exercises.map { standardExercises.localized(it, useGerman) }
        if (localized == current.snapshot.exercises) return
        updateState { state -> state.copy(snapshot = state.snapshot.copy(exercises = localized)) }
    }

    /**
     * Setup and execution to show for [variant]: the user's own texts, completed by the standard
     * ones.
     */
    fun instructions(variant: Variant): ExerciseInstructions? =
        standardExercises.instructions(
            variant = variant,
            exerciseName = exerciseName(variant),
            equipment = EquipmentCatalog.baseType(variant.equipment),
        )

    /** Standard setup and execution of [variant] when it is, or matches, a standard exercise. */
    fun standardInstructions(variant: Variant): ExerciseInstructions? =
        standardExercises.standardInstructions(
            variant = variant,
            exerciseName = exerciseName(variant),
            equipment = EquipmentCatalog.baseType(variant.equipment),
        )

    private fun exerciseName(variant: Variant): String =
        _state.value.snapshot.exercises.firstOrNull { it.id == variant.exerciseId }?.name.orEmpty()

    // MARK: - Plans & Versions

    fun createPlan(name: String, initialVersion: PlanVersion, durationCycles: Int? = null): Plan {
        val plan =
            Plan(
                name = name.trim(),
                versions = listOf(initialVersion),
                durationCycles = durationCycles,
            )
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
            val updatedPlans =
                current.snapshot.plans.map { plan ->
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

    /**
     * Adds a plan version with the changes of a workout. Does nothing when the day was changed
     * meanwhile.
     */
    fun applyPlanUpdate(update: PlanUpdate, reason: String) {
        val plan = _state.value.snapshot.plans.firstOrNull { it.id == update.planId } ?: return
        val version = update.newVersion(plan, createdAt = now(), reason = reason) ?: return
        appendPlanVersion(version, plan.id)
    }

    /** Plans the number of cycles, or removes the end of the plan with null. */
    fun setPlanDuration(cycles: Int?, planId: UUID) {
        updatePlan(planId) { it.copy(durationCycles = cycles) }
    }

    /** Leaves the day out of the current cycle without logging a session. */
    fun skipTrainingDay(dayId: UUID, planId: UUID) {
        val skip = SkippedTrainingDay(trainingDayId = dayId, skippedAt = now())
        updatePlan(planId) { it.copy(skippedDays = it.skippedDays + skip) }
    }

    fun undoSkippedDay(skipId: UUID, planId: UUID) {
        updatePlan(planId) { plan ->
            plan.copy(skippedDays = plan.skippedDays.filterNot { it.id == skipId })
        }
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
                activePlanId =
                    if (current.activePlanId == id) remaining.firstOrNull()?.id
                    else current.activePlanId,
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

    /**
     * [layout] is only known right after the workout. Without it, as after editing, the workout is
     * no longer compared with its plan. [plannedWorkoutId] is the planned workout that the session
     * completes.
     */
    fun saveSession(
        session: WorkoutSession,
        layout: List<WorkoutLayoutEntry> = emptyList(),
        plannedWorkoutId: UUID? = null,
    ) {
        val isNew = _state.value.snapshot.sessions.none { it.id == session.id }
        updateState(GymStoreChange.SessionSaved(session.id, isNew)) { current ->
            val existing = current.snapshot.sessions
            val updated =
                if (existing.any { it.id == session.id }) {
                    existing.map { if (it.id == session.id) session else it }
                } else {
                    existing + session
                }
            val layouts = current.recentWorkoutLayouts.without(session.id)
            current.copy(
                snapshot =
                    current.snapshot.copy(
                        sessions = updated,
                        // The planned workout may have been deleted during the session.
                        plannedWorkouts =
                            current.snapshot.plannedWorkouts.map {
                                if (it.id == plannedWorkoutId) it.completedWith(session) else it
                            },
                    ),
                recentWorkoutLayouts =
                    if (session.isFreeWorkout || layout.isEmpty()) {
                        layouts
                    } else {
                        (layouts + RecentWorkoutLayout(session.id.toString(), layout)).takeLast(
                            RecentWorkoutLayout.LIMIT
                        )
                    },
            )
        }
    }

    /**
     * Changes of a recent workout that its plan can take over. `null` when it followed the plan,
     * was edited, or when the plan day changed since.
     */
    fun planUpdate(session: WorkoutSession): PlanUpdate? {
        val id = session.id.toString()
        val recent = _state.value.recentWorkoutLayouts.firstOrNull { it.sessionId == id }
        return PlanUpdate.detect(
            session.planVersionId,
            session.trainingDayId,
            recent?.layout.orEmpty(),
            _state.value.snapshot.plans,
        )
    }

    private fun List<RecentWorkoutLayout>.without(sessionId: UUID) = filterNot {
        it.sessionId == sessionId.toString()
    }

    fun deleteSession(id: UUID) {
        updateState(GymStoreChange.SessionDeleted(id)) { current ->
            current.copy(
                snapshot =
                    current.snapshot.copy(
                        sessions = current.snapshot.sessions.filterNot { it.id == id }
                    ),
                recentWorkoutLayouts = current.recentWorkoutLayouts.without(id),
            )
        }
    }

    fun deleteAllSessions() {
        updateState(GymStoreChange.AllSessionsDeleted) { current ->
            current.copy(
                snapshot = current.snapshot.copy(sessions = emptyList()),
                recentWorkoutLayouts = emptyList(),
            )
        }
    }

    // MARK: - Planned workouts

    /** Adds the workout or replaces the one with the same id. */
    fun savePlannedWorkout(workout: PlannedWorkout) {
        updateState { current ->
            val others = current.snapshot.plannedWorkouts.filterNot { it.id == workout.id }
            current.copy(snapshot = current.snapshot.copy(plannedWorkouts = others + workout))
        }
    }

    /** Sessions that were logged with the workout stay. */
    fun deletePlannedWorkout(id: UUID) {
        updateState { current ->
            current.copy(
                snapshot =
                    current.snapshot.copy(
                        plannedWorkouts = current.snapshot.plannedWorkouts.filterNot { it.id == id }
                    )
            )
        }
    }

    // MARK: - Body weight

    /** Adds the entry or replaces the one with the same id. */
    fun saveBodyWeight(entry: BodyWeightEntry) {
        if (!BodyWeightEntry.isValid(entry.weight)) return
        val isNew = _state.value.snapshot.bodyWeights.none { it.id == entry.id }
        updateState(GymStoreChange.BodyWeightSaved(entry.id, isNew)) {
            it.withBodyWeights(listOf(entry))
        }
    }

    /**
     * Adds or replaces entries that were read from Health Connect, which does not count as a change
     * by the user.
     */
    fun importBodyWeights(entries: List<BodyWeightEntry>) {
        if (entries.isEmpty()) return
        updateState { it.withBodyWeights(entries) }
    }

    private fun GymStoreState.withBodyWeights(entries: List<BodyWeightEntry>): GymStoreState {
        val ids = entries.map { it.id }.toSet()
        val others = snapshot.bodyWeights.filterNot { it.id in ids }
        return copy(
            snapshot = snapshot.copy(bodyWeights = (others + entries).sortedBy { it.measuredAt })
        )
    }

    fun deleteBodyWeight(id: UUID) {
        updateState(GymStoreChange.BodyWeightDeleted(id)) { current ->
            current.copy(
                snapshot =
                    current.snapshot.copy(
                        bodyWeights = current.snapshot.bodyWeights.filterNot { it.id == id }
                    )
            )
        }
    }

    /**
     * Not reported as a change, because the health store is only changed when the user asks for it.
     */
    fun deleteAllBodyWeights() {
        updateState { it.copy(snapshot = it.snapshot.copy(bodyWeights = emptyList())) }
    }

    /**
     * Permanently deletes all training data, body weights and local variant media on this device.
     */
    fun deleteAllData() {
        val isStored =
            updateState(GymStoreChange.AllDataDeleted) { current ->
                GymStoreState(
                    snapshot = GymDataSnapshot(weightUnit = current.snapshot.weightUnit),
                    dataResetCount = current.dataResetCount + 1,
                )
            }
        if (isStored) mediaStorage.deleteAll()
    }

    // MARK: - Backup & Import

    /** The photos and videos of a variant that exist on the device. */
    fun mediaFilesOf(variantId: UUID): List<String> =
        _state.value.localMediaByVariant[variantId].orEmpty().filter {
            mediaStorage.fileFor(it) != null
        }

    /** The main images of all variants that have one whose file exists on the device. */
    fun availableMainImages(): Map<UUID, MainImage> =
        _state.value.mainImageByVariant.filterValues { mediaStorage.fileFor(it.filename) != null }

    /** All photos and videos that exist on the device, in the order of the variants. */
    val storedMediaFiles: List<StoredMediaFile>
        get() =
            _state.value.snapshot.variants.flatMap { variant ->
                _state.value.localMediaByVariant[variant.id].orEmpty().mapNotNull { filename ->
                    val mainImage = _state.value.mainImageByVariant[variant.id]
                    mediaStorage.fileFor(filename)?.let {
                        StoredMediaFile(
                            variant.id,
                            it,
                            mainImage = mainImage?.takeIf { it.filename == filename }?.crop,
                        )
                    }
                }
            }

    val storedMediaIds: Set<UUID>
        get() = storedMediaFiles.mapNotNull { MediaBackupFile.idOfStoredFile(it.file.name) }.toSet()

    /**
     * Imports a backup and the media that was unpacked from it. Media whose variant does not exist
     * afterwards is left out. A main image is only taken over by a variant without one. Returns the
     * number of added media files, or `null` when the import failed.
     */
    fun importBackup(imported: GymDataSnapshot, media: UnpackedMediaBackup?): Int? {
        mergeImportedSnapshot(imported)
        if (_state.value.lastError != null) return null
        if (media == null) return 0
        val variantIds = _state.value.snapshot.variants.map { it.id }.toSet()
        val adopted =
            media.files
                .filter { it.variantId in variantIds }
                .mapNotNull { file ->
                    mediaStorage.adopt(file, media.directory)?.let { file to it }
                }
        if (adopted.isEmpty()) return 0
        updateState { current ->
            val merged = current.localMediaByVariant.toMutableMap()
            val mainImages = current.mainImageByVariant.toMutableMap()
            for ((file, filename) in adopted) {
                merged[file.variantId] = (merged[file.variantId].orEmpty() + filename).distinct()
                file.mainImage?.let {
                    mainImages.putIfAbsent(file.variantId, MainImage(filename, it))
                }
            }
            current.copy(localMediaByVariant = merged, mainImageByVariant = mainImages)
        }
        if (_state.value.lastError != null) {
            // A file that was on the device before is still in use.
            val stored = _state.value.localMediaByVariant.values.flatten().toSet()
            adopted.map { it.second }.filter { it !in stored }.forEach(mediaStorage::delete)
            return null
        }
        return adopted.size
    }

    fun exportBackupJson(): String =
        BackupCodec.export(_state.value.snapshot, exportedAt = now(), prettyPrinted = true)

    /** Previews what importing the backup [rawJson] would add. */
    fun previewBackup(rawJson: String): BackupMergePreview =
        BackupCodec.previewImport(
            rawJson,
            _state.value.snapshot,
            standardExercises,
            keepingVariantIds = variantIdsWithMedia(_state.value),
        )

    private fun variantIdsWithMedia(state: GymStoreState): Set<UUID> =
        state.localMediaByVariant.filterValues { it.isNotEmpty() }.keys

    /**
     * Merges incoming data strictly by UUID. Only standard exercises the user never touched give
     * way to the incoming version. An id that [imported] contains twice is stored once, with its
     * first entry.
     */
    fun mergeImportedSnapshot(imported: GymDataSnapshot) {
        val incoming = imported.keepingFirstEntryOfEachId()
        updateState { current ->
            val existing =
                standardExercises.importBase(
                    existing = current.snapshot,
                    incoming = incoming,
                    keepingVariantIds = variantIdsWithMedia(current),
                )
            val adapted = incoming.adaptingWeightUnitTo(existing)
            val gymIds = existing.gyms.map { it.id }.toSet()
            val exIds = existing.exercises.map { it.id }.toSet()
            val varIds = existing.variants.map { it.id }.toSet()
            val planIds = existing.plans.map { it.id }.toSet()
            val sessionIds = existing.sessions.map { it.id }.toSet()
            val bodyWeightIds = existing.bodyWeights.map { it.id }.toSet()
            val plannedWorkoutIds = existing.plannedWorkouts.map { it.id }.toSet()

            val mergedPlans = existing.plans + incoming.plans.filter { it.id !in planIds }
            val merged =
                existing.copy(
                    weightUnit = adapted.weightUnit,
                    gyms = existing.gyms + adapted.gyms.filter { it.id !in gymIds },
                    exercises = existing.exercises + incoming.exercises.filter { it.id !in exIds },
                    variants =
                        existing.variants +
                            incoming.variants.filter { it.id !in varIds }.map { it.normalized() },
                    plans = mergedPlans,
                    sessions =
                        existing.sessions + incoming.sessions.filter { it.id !in sessionIds },
                    bodyWeights =
                        (existing.bodyWeights +
                                incoming.bodyWeights.filter { it.id !in bodyWeightIds })
                            .sortedBy { it.measuredAt },
                    plannedWorkouts =
                        existing.plannedWorkouts +
                            incoming.plannedWorkouts.filter { it.id !in plannedWorkoutIds },
                )
            current.copy(
                snapshot = merged,
                activePlanId = current.activePlanId ?: mergedPlans.newest?.id,
            )
        }
    }

    private fun List<Gym>.withoutPlatesOf(variantIds: Set<UUID>): List<Gym> = map { gym ->
        gym.copy(
            plateSetAssignments = gym.plateSetAssignments.filterNot { it.variantId in variantIds }
        )
    }

    /** [change] is reported after the new state was saved. Returns whether it was. */
    private fun updateState(
        change: GymStoreChange? = null,
        transform: (GymStoreState) -> GymStoreState,
    ): Boolean {
        // After a failed load the state is empty, and saving it would replace the stored data.
        if (_state.value.loadFailure != null) return false
        val next = transform(_state.value)
        try {
            storage.saveSnapshot(next.snapshot, now = now())
            storage.saveMeta(
                GymLocalMeta(
                    workoutColumn = next.workoutColumn.rawValue,
                    suggestsWeights = next.suggestsWeights,
                    startsAtBestSet = next.progressionOptions.startsAtBestSet,
                    lastSelectedGymId = next.lastSelectedGymId?.toString(),
                    activePlanId = next.activePlanId?.toString(),
                    hasRequestedNotificationPermission = next.hasRequestedNotificationPermission,
                    localMediaByVariant = next.localMediaByVariant.mapKeys { it.key.toString() },
                    mainImageByVariant = next.mainImageByVariant.mapKeys { it.key.toString() },
                    offeredStandardExerciseIds =
                        next.offeredStandardExerciseIds.map { it.toString() },
                    recentWorkoutLayouts = next.recentWorkoutLayouts,
                    pinnedVariantIds = next.pinnedVariantIds.map { it.toString() },
                )
            )
            _state.value = next.copy(lastError = null)
        } catch (e: Exception) {
            _state.value = _state.value.copy(lastError = e.message ?: "Failed to save local data.")
            return false
        }
        change?.let { onChange?.invoke(it) }
        return true
    }

    private fun Map<UUID, MainImage>.with(variantId: UUID, image: MainImage?) =
        if (image == null) this - variantId else this + (variantId to image)

    private fun parseUuidOrNull(raw: String): UUID? =
        try {
            UUID.fromString(raw)
        } catch (_: Exception) {
            null
        }
}
