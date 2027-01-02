import Foundation
import GymCore
import Observation
import SwiftData

/// A change of the user that other parts of the app can follow. Imported data is not reported.
enum GymStoreChange {
    case sessionSaved(UUID, isNew: Bool)
    case sessionDeleted(UUID)
    case bodyWeightSaved(UUID, isNew: Bool)
    case bodyWeightDeleted(UUID)
    case allSessionsDeleted
    case allDataDeleted
}

/// Central `@MainActor` store mediating between SwiftUI views, SwiftData persistence, and `GymCore`.
@MainActor
@Observable
final class GymStore {
    static let suggestsWeightsKey = "training.suggestsWeights"
    static let startsAtBestSetKey = "training.startsAtBestSet"
    static let workoutColumnKey = "training.workoutColumn"
    static let pinnedVariantsKey = "statistics.pinnedVariants"

    let modelContainer: ModelContainer
    let now: @Sendable () -> Date
    private let offeredStandardExercises: OfferedStandardExercises
    private let recentWorkoutLayouts: RecentWorkoutLayouts
    private let userDefaults: UserDefaults
    /// Called on every change by the user, after it was saved.
    @ObservationIgnored var onChange: ((GymStoreChange) -> Void)?

    private(set) var snapshot = GymDataSnapshot()
    private(set) var localMediaByVariant: [UUID: VariantLocalMedia] = [:]
    private(set) var workoutColumn: WorkoutColumn = .none
    /// Without suggestions, sets start with the values of the last session.
    private(set) var suggestsWeights: Bool
    /// How the suggestions are made while they are on.
    private(set) var progressionOptions: ProgressionOptions
    /// Variants that the statistics always show, in the order in which they were pinned.
    private(set) var pinnedVariantIds: [UUID]
    private(set) var lastSelectedGymId: UUID?
    private(set) var activePlanId: UUID?
    private(set) var hasRequestedNotificationPermission: Bool = false
    private(set) var dataResetCount: Int = 0
    private(set) var lastError: String?

    init(
        modelContainer: ModelContainer,
        now: @escaping @Sendable () -> Date = { Date() },
        userDefaults: UserDefaults = .standard
    ) {
        self.modelContainer = modelContainer
        self.now = now
        self.userDefaults = userDefaults
        suggestsWeights = userDefaults.object(forKey: Self.suggestsWeightsKey) as? Bool ?? true
        progressionOptions = ProgressionOptions(
            startsAtBestSet: userDefaults.object(forKey: Self.startsAtBestSetKey) as? Bool ?? true
        )
        pinnedVariantIds = (userDefaults.stringArray(forKey: Self.pinnedVariantsKey) ?? [])
            .compactMap(UUID.init(uuidString:))
        offeredStandardExercises = OfferedStandardExercises(userDefaults: userDefaults)
        recentWorkoutLayouts = RecentWorkoutLayouts(userDefaults: userDefaults)
        reload()
    }

    var activePlan: Plan? {
        if let activePlanId, let match = snapshot.plans.first(where: { $0.id == activePlanId }) {
            return match
        }
        return snapshot.plans.first
    }

    /// Default unit. Workouts at a gym use `weightUnit(forGym:)`.
    var weightUnit: WeightUnit {
        snapshot.weightUnit
    }

    func weightUnit(forGym gymId: UUID?) -> WeightUnit {
        snapshot.weightUnit(forGym: gymId)
    }

    func weightUnit(for variant: Variant) -> WeightUnit {
        snapshot.weightUnit(for: variant)
    }

    var isEmptyFirstLaunch: Bool {
        snapshot.plans.isEmpty && snapshot.sessions.isEmpty && snapshot.plannedWorkouts.isEmpty
    }

    func reload() {
        let context = modelContainer.mainContext
        do {
            let settings = try GymCoreMapper.fetchOrCreateSettings(in: context)
            snapshot = try GymCoreMapper.loadSnapshot(from: context)
            localMediaByVariant = try GymCoreMapper.loadLocalMedia(from: context)
            // Before there was a choice, the settings stored only whether the RIR column is shown.
            workoutColumn =
                userDefaults.string(forKey: Self.workoutColumnKey)
                .flatMap { WorkoutColumn(rawValue: $0) }
                ?? (settings.showRIRColumn ? WorkoutColumn.rir : WorkoutColumn.none)
            lastSelectedGymId = settings.lastSelectedGymId
            activePlanId = settings.activePlanId
            hasRequestedNotificationPermission = settings.hasRequestedNotificationPermission
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    func clearError() {
        lastError = nil
    }

    // MARK: - Settings

    func setWeightUnit(_ unit: WeightUnit) {
        perform { context in
            let settings = try GymCoreMapper.fetchOrCreateSettings(in: context)
            settings.weightUnitRaw = unit.rawValue
            try context.save()
        }
    }

    func setWorkoutColumn(_ column: WorkoutColumn) {
        userDefaults.set(column.rawValue, forKey: Self.workoutColumnKey)
        workoutColumn = column
    }

    func setSuggestsWeights(_ suggests: Bool) {
        userDefaults.set(suggests, forKey: Self.suggestsWeightsKey)
        suggestsWeights = suggests
    }

    func setStartsAtBestSet(_ starts: Bool) {
        userDefaults.set(starts, forKey: Self.startsAtBestSetKey)
        progressionOptions.startsAtBestSet = starts
    }

    func setPinned(_ isPinned: Bool, variantId: UUID) {
        let others = pinnedVariantIds.filter { $0 != variantId }
        savePinnedVariants(isPinned ? others + [variantId] : others)
    }

    private func savePinnedVariants(_ ids: [UUID]) {
        userDefaults.set(ids.map(\.uuidString), forKey: Self.pinnedVariantsKey)
        pinnedVariantIds = ids
    }

    func setLastSelectedGym(_ gymId: UUID?) {
        perform { context in
            let settings = try GymCoreMapper.fetchOrCreateSettings(in: context)
            settings.lastSelectedGymId = gymId
            try context.save()
        }
    }

    func setActivePlan(_ planId: UUID?) {
        perform { context in
            let settings = try GymCoreMapper.fetchOrCreateSettings(in: context)
            settings.activePlanId = planId
            try context.save()
        }
    }

    func markNotificationPermissionRequested() {
        perform { context in
            let settings = try GymCoreMapper.fetchOrCreateSettings(in: context)
            settings.hasRequestedNotificationPermission = true
            try context.save()
        }
    }

    // MARK: - Gyms

    @discardableResult
    func addGym(name: String, selectAsCurrent: Bool = true) -> Gym? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let gym = Gym(name: trimmed)
        perform { context in
            context.insert(SchemaV1.SDGym(id: gym.id, name: gym.name, createdAt: self.now()))
            if selectAsCurrent {
                let settings = try GymCoreMapper.fetchOrCreateSettings(in: context)
                settings.lastSelectedGymId = gym.id
            }
            try context.save()
        }
        return gym
    }

    func renameGym(id: UUID, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        perform { context in
            let models = try context.fetch(FetchDescriptor<SchemaV1.SDGym>())
            if let model = models.first(where: { $0.id == id }) {
                model.name = trimmed
                try context.save()
            }
        }
    }

    /// Sets the unit of the gym, or lets it follow the default unit with nil.
    func setWeightUnit(_ unit: WeightUnit?, ofGym gymId: UUID) {
        perform { context in
            try GymCoreMapper.saveWeightUnit(unit, ofGym: gymId, in: context)
            try context.save()
        }
    }

    /// Marks the gym as inactive, so that it is not offered for new workouts, or as active again. An inactive gym
    /// cannot stay selected for the next workout.
    func setInactive(_ isInactive: Bool, ofGym gymId: UUID) {
        perform { context in
            try GymCoreMapper.saveInactive(isInactive, ofGym: gymId, in: context)
            let settings = try GymCoreMapper.fetchOrCreateSettings(in: context)
            if isInactive, settings.lastSelectedGymId == gymId {
                settings.lastSelectedGymId = nil
            }
            try context.save()
        }
    }

    /// Changes the plate sets of the gym or which variant uses them.
    func updatePlates(ofGym gymId: UUID, _ change: (inout Gym) -> Void) {
        guard var gym = snapshot.gyms.first(where: { $0.id == gymId }) else { return }
        change(&gym)
        perform { context in
            try GymCoreMapper.savePlates(of: gym, in: context)
            try context.save()
        }
    }

    func deleteGym(id: UUID) {
        perform { context in
            let gyms = try context.fetch(FetchDescriptor<SchemaV1.SDGym>())
            if let gym = gyms.first(where: { $0.id == id }) {
                context.delete(gym)
            }
            try GymCoreMapper.saveWeightUnit(nil, ofGym: id, in: context)
            try GymCoreMapper.saveInactive(false, ofGym: id, in: context)
            try GymCoreMapper.deletePlates(ofGym: id, from: context)
            try GymCoreMapper.removeGym(id, fromPlannedWorkoutsIn: context)
            let variants = try context.fetch(FetchDescriptor<SchemaV1.SDVariant>())
            for variant in variants where variant.gymIds.contains(id) {
                variant.gymIds.removeAll { $0 == id }
            }
            let settings = try GymCoreMapper.fetchOrCreateSettings(in: context)
            if settings.lastSelectedGymId == id {
                settings.lastSelectedGymId = nil
            }
            try context.save()
        }
    }

    // MARK: - Exercises & Variants

    @discardableResult
    func saveExercise(_ exercise: Exercise) -> Exercise {
        perform { context in
            let existing = try context.fetch(FetchDescriptor<SchemaV1.SDExercise>())
                .first { $0.id == exercise.id }
            if let existing {
                existing.name = exercise.name
                existing.primaryMuscles = exercise.primaryMuscles
                existing.secondaryMuscles = exercise.secondaryMuscles
                existing.exerciseDescription = exercise.description
            } else {
                context.insert(
                    SchemaV1.SDExercise(
                        id: exercise.id,
                        name: exercise.name,
                        primaryMuscles: exercise.primaryMuscles,
                        secondaryMuscles: exercise.secondaryMuscles,
                        exerciseDescription: exercise.description
                    )
                )
            }
            try GymCoreMapper.saveDefaultRest(
                exercise.defaultRestSeconds,
                ofExercise: exercise.id,
                in: context
            )
            try context.save()
        }
        return exercise
    }

    func deleteExercise(id: UUID) {
        perform { context in
            let exercises = try context.fetch(FetchDescriptor<SchemaV1.SDExercise>())
            if let target = exercises.first(where: { $0.id == id }) {
                context.delete(target)
            }
            try GymCoreMapper.deleteDefaultRests(ofExercises: [id], from: context)
            let variants = try context.fetch(FetchDescriptor<SchemaV1.SDVariant>())
            let removed = variants.filter { $0.exerciseId == id }
            try GymCoreMapper.deleteDetails(ofVariants: Set(removed.map(\.id)), from: context)
            for variant in removed {
                context.delete(variant)
            }
            try context.save()
        }
    }

    /// Names of the gyms with `variant`.
    func availabilitySummary(of variant: Variant) -> String {
        if variant.gymAvailability == .allGyms {
            return String(appLocalized: "All gyms")
        }
        let names = snapshot.gyms.filter { variant.gymIds.contains($0.id) }.map(\.name)
        return names.isEmpty
            ? String(appLocalized: "No gym assigned") : names.joined(separator: ", ")
    }

    /// Name or equipment of `variant`, with its gyms if another one of `variants` is called the same.
    func distinctName(of variant: Variant, among variants: [Variant]) -> String {
        let name = AppFormatting.variantName(variant)
        let isAmbiguous = variants.contains {
            $0.id != variant.id && AppFormatting.variantName($0) == name
        }
        return isAmbiguous ? "\(name) (\(availabilitySummary(of: variant)))" : name
    }

    /// Name or equipment that tells the variants of an exercise apart, or nil without a variant.
    func variantLabel(id: UUID?) -> String? {
        guard let variant = snapshot.variants.first(where: { $0.id == id }) else { return nil }
        let name = AppFormatting.variantName(variant)
        return name.isEmpty ? nil : name
    }

    /// Without `localMediaFilenames` the photos, videos and main image of the variant stay.
    @discardableResult
    func saveVariant(
        _ variant: Variant,
        localMediaFilenames: [String]? = nil,
        mainImage: MainImage? = nil
    ) -> Variant {
        storeVariant(variant, localMediaFilenames: localMediaFilenames, mainImage: mainImage)
        return variant
    }

    /// Stores an edited variant and returns it, or nil when that failed. Afterwards the files that the stored data does
    /// not refer to are deleted: those removed in the edit, or those added in it when storing failed.
    func saveVariant(_ variant: Variant, attachments: AttachmentDraft) -> Variant? {
        let isStored = storeVariant(
            variant,
            localMediaFilenames: attachments.current,
            mainImage: attachments.mainImage
        )
        let obsolete =
            isStored ? attachments.obsoleteAfterSaving : attachments.obsoleteAfterDiscarding
        obsolete.forEach(LocalMediaStorage.delete(filename:))
        return isStored ? variant : nil
    }

    @discardableResult
    private func storeVariant(
        _ variant: Variant,
        localMediaFilenames: [String]?,
        mainImage: MainImage?
    ) -> Bool {
        perform { context in
            try GymCoreMapper.saveVariant(
                variant,
                localMediaFilenames: localMediaFilenames,
                mainImage: mainImage,
                in: context
            )
            try context.save()
        }
    }

    /// Combines variants of one machine into `keptId`, see `GymDataSnapshot.mergingVariants(_:into:)`. A blank `name`
    /// keeps the name that results from them. Returns false when nothing was changed.
    func mergeVariants(_ ids: Set<UUID>, into keptId: UUID, name: String) -> Bool {
        guard let merged = snapshot.mergingVariants(ids, into: keptId),
            var kept = merged.variants.first(where: { $0.id == keptId })
        else { return false }
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { kept.name = name }
        let removedIds = ids.subtracting([keptId])
        let media = snapshot.variants
            .filter { ids.contains($0.id) }
            .sorted { $0.id == keptId && $1.id != keptId }
            .compactMap { localMediaByVariant[$0.id] }
        let filenames = media.flatMap(\.localFilenames)
        let mainImage = media.lazy.compactMap(\.mainImage).first
        lastError = nil
        perform { context in
            do {
                for model in try context.fetch(FetchDescriptor<SchemaV1.SDSessionExercise>())
                where removedIds.contains(model.variantId) {
                    model.variantId = keptId
                }
                for model in try context.fetch(FetchDescriptor<SchemaV1.SDVariant>())
                where removedIds.contains(model.id) {
                    context.delete(model)
                }
                try GymCoreMapper.deleteDetails(ofVariants: removedIds, from: context)
                try GymCoreMapper.saveVariant(
                    kept,
                    localMediaFilenames: filenames,
                    mainImage: mainImage,
                    in: context
                )
                for (gym, former) in zip(merged.gyms, snapshot.gyms)
                where gym.plateSetAssignments != former.plateSetAssignments {
                    try GymCoreMapper.savePlates(of: gym, in: context)
                }
                try context.save()
            } catch {
                // Otherwise a later save would store a part of the change.
                context.rollback()
                throw error
            }
        }
        guard lastError == nil else { return false }
        if let index = pinnedVariantIds.firstIndex(where: ids.contains) {
            var pinned = pinnedVariantIds
            pinned[index] = keptId
            savePinnedVariants(
                pinned.enumerated()
                    .filter { $0.offset == index || !ids.contains($0.element) }
                    .map(\.element)
            )
        }
        return true
    }

    /// Changes only the machine settings of a variant, for example during a workout.
    func saveSettings(_ settings: String, ofVariant id: UUID) {
        guard var variant = snapshot.variants.first(where: { $0.id == id }) else { return }
        variant.settings = settings.trimmingCharacters(in: .whitespacesAndNewlines)
        saveVariant(variant)
    }

    /// Assigns an existing variant to `gymId` so the same machine/variant shares one history across gyms.
    func adoptVariant(_ variantId: UUID, forGym gymId: UUID) {
        perform { context in
            guard
                let model = try context.fetch(FetchDescriptor<SchemaV1.SDVariant>())
                    .first(where: { $0.id == variantId })
            else { return }
            if model.gymAvailabilityRaw != GymAvailability.allGyms.rawValue
                && !model.gymIds.contains(gymId)
            {
                model.gymIds.append(gymId)
                try context.save()
            }
        }
    }

    /// Unassigns a gym-specific variant from `gymId` without deleting the variant or its history.
    func removeVariant(_ variantId: UUID, fromGym gymId: UUID) {
        perform { context in
            guard
                let model = try context.fetch(FetchDescriptor<SchemaV1.SDVariant>())
                    .first(where: { $0.id == variantId })
            else { return }
            if model.gymIds.contains(gymId) {
                model.gymIds.removeAll { $0 == gymId }
                try context.save()
            }
        }
    }

    func deleteVariant(id: UUID) {
        perform { context in
            if let target = try context.fetch(FetchDescriptor<SchemaV1.SDVariant>())
                .first(where: { $0.id == id })
            {
                context.delete(target)
                try GymCoreMapper.deleteDetails(ofVariants: [id], from: context)
                try context.save()
            }
        }
    }

    /// Adds the standard exercises that this library has never been offered. Exercises the user deleted
    /// do not come back, and own exercises with the same name are not duplicated. Returns the added count.
    @discardableResult
    func addStandardExercises(useGerman: Bool) -> Int {
        // After a failed load the snapshot is empty and cannot tell what already exists.
        guard lastError == nil else { return 0 }
        let catalogIds = Set(StandardExerciseCatalog.bundled.exercises.map(\.id))
        let offeredIds = offeredStandardExercises.ids
        guard !catalogIds.isSubset(of: offeredIds) else { return 0 }

        let missing = StandardExerciseCatalog.bundled.missingEntries(
            in: snapshot,
            offeredIds: offeredIds
        )
        perform { context in
            for entry in missing {
                context.insert(GymCoreMapper.makeExerciseModel(entry.exercise(german: useGerman)))
                for variant in entry.variants {
                    context.insert(
                        GymCoreMapper.makeVariantModel(variant.variant(exerciseId: entry.id))
                    )
                }
            }
            try context.save()
        }
        guard lastError == nil else { return 0 }
        offeredStandardExercises.insert(catalogIds)
        return missing.count
    }

    /// Switches the standard exercises to the app language. Names and descriptions the user changed stay.
    /// Returns the new name for every old name that changed.
    @discardableResult
    func localizeStandardExercises(useGerman: Bool) -> [String: String] {
        guard lastError == nil else { return [:] }
        let oldNames = Dictionary(
            snapshot.exercises.map { ($0.id, $0.name) },
            uniquingKeysWith: { first, _ in first }
        )
        let catalog = StandardExerciseCatalog.bundled
        let changed = snapshot.exercises.compactMap { exercise -> (UUID, Exercise)? in
            let localized = catalog.localized(exercise, german: useGerman)
            return localized == exercise ? nil : (exercise.id, localized)
        }
        guard !changed.isEmpty else { return [:] }
        let changedById = Dictionary(changed, uniquingKeysWith: { first, _ in first })
        perform { context in
            for model in try context.fetch(FetchDescriptor<SchemaV1.SDExercise>()) {
                guard let exercise = changedById[model.id] else { continue }
                model.name = exercise.name
                model.exerciseDescription = exercise.description
            }
            try context.save()
        }
        guard lastError == nil else { return [:] }
        return Dictionary(
            changed.compactMap { id, exercise in oldNames[id].map { ($0, exercise.name) } },
            uniquingKeysWith: { first, _ in first }
        )
    }

    /// Setup and execution to show for `variant`: the user's own texts, completed by the standard ones.
    func instructions(for variant: Variant) -> ExerciseInstructions? {
        StandardExerciseCatalog.bundled.instructions(
            for: variant,
            exerciseName: exerciseName(of: variant),
            equipment: EquipmentCatalog.baseType(variant.equipment)
        )
    }

    /// Standard setup and execution of `variant` when it is, or matches, a standard exercise.
    func standardInstructions(for variant: Variant) -> ExerciseInstructions? {
        StandardExerciseCatalog.bundled.standardInstructions(
            for: variant,
            exerciseName: exerciseName(of: variant),
            equipment: EquipmentCatalog.baseType(variant.equipment)
        )
    }

    private func exerciseName(of variant: Variant) -> String {
        snapshot.exercises.first { $0.id == variant.exerciseId }?.name ?? ""
    }

    // MARK: - Plans & Versions

    @discardableResult
    func createPlan(name: String, initialVersion: PlanVersion, durationCycles: Int? = nil) -> Plan {
        let plan = Plan(name: name, versions: [initialVersion], durationCycles: durationCycles)
        perform { context in
            try GymCoreMapper.insertPlan(plan, in: context)
            let settings = try GymCoreMapper.fetchOrCreateSettings(in: context)
            if settings.activePlanId == nil {
                settings.activePlanId = plan.id
            }
            try context.save()
        }
        return plan
    }

    func appendPlanVersion(_ version: PlanVersion, toPlan planId: UUID, newName: String? = nil) {
        perform { context in
            guard
                let model = try context.fetch(FetchDescriptor<SchemaV1.SDPlan>())
                    .first(where: { $0.id == planId })
            else { return }
            if let newName, !newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                model.name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let nextIndex = (model.versions.map(\.orderIndex).max() ?? -1) + 1
            let versionModel = GymCoreMapper.makePlanVersionModel(version, orderIndex: nextIndex)
            versionModel.plan = model
            model.versions.append(versionModel)
            GymCoreMapper.insertWarmUps(
                of: version,
                storedAs: versionModel,
                planId: planId,
                in: context
            )
            try context.save()
        }
    }

    /// Adds a plan version with the changes of a workout. Does nothing when the day was changed meanwhile.
    func applyPlanUpdate(_ update: PlanUpdate, reason: String) {
        guard let plan = snapshot.plans.first(where: { $0.id == update.planId }),
            let version = update.newVersion(of: plan, createdAt: now(), reason: reason)
        else { return }
        appendPlanVersion(version, toPlan: plan.id)
    }

    /// Plans the number of cycles, or removes the end of the plan with nil.
    func setPlanDuration(_ cycles: Int?, ofPlan planId: UUID) {
        perform { context in
            try GymCoreMapper.saveDuration(cycles, ofPlan: planId, in: context)
            try context.save()
        }
    }

    func deletePlan(id: UUID) {
        perform { context in
            if let model = try context.fetch(FetchDescriptor<SchemaV1.SDPlan>())
                .first(where: { $0.id == id })
            {
                context.delete(model)
            }
            try GymCoreMapper.deleteDetails(ofPlan: id, from: context)
            let remaining = try context.fetch(FetchDescriptor<SchemaV1.SDPlan>())
                .filter { $0.id != id }
            let settings = try GymCoreMapper.fetchOrCreateSettings(in: context)
            if settings.activePlanId == id {
                settings.activePlanId = remaining.first?.id
            }
            try context.save()
        }
    }

    func deleteAllPlans() {
        perform { context in
            try GymCoreMapper.deleteAllPlans(from: context)
            let settings = try GymCoreMapper.fetchOrCreateSettings(in: context)
            settings.activePlanId = nil
            try context.save()
        }
    }

    // MARK: - Plan cycle

    func cycleStatus(of plan: Plan) -> PlanCycleStatus? {
        PlanCycle.status(of: plan, sessions: snapshot.sessions)
    }

    /// Leaves the day out of the current cycle without logging a session.
    func skipTrainingDay(_ dayId: UUID, inPlan planId: UUID) {
        let skip = SkippedTrainingDay(trainingDayId: dayId, skippedAt: now())
        perform { context in
            context.insert(GymCoreMapper.makeSkippedDayModel(skip, planId: planId))
            try context.save()
        }
    }

    func undoSkippedDay(id: UUID) {
        perform { context in
            for skip in try context.fetch(FetchDescriptor<SchemaV2.SDSkippedTrainingDay>())
            where skip.id == id {
                context.delete(skip)
            }
            try context.save()
        }
    }

    // MARK: - Sessions

    /// `layout` is only known right after the workout. Without it, as after editing, the workout is no longer compared
    /// with its plan. `plannedWorkoutId` is the planned workout that the session completes.
    func saveSession(
        _ session: WorkoutSession,
        layout: [WorkoutLayoutEntry] = [],
        completing plannedWorkoutId: UUID? = nil
    ) {
        let isNew = !snapshot.sessions.contains { $0.id == session.id }
        perform(.sessionSaved(session.id, isNew: isNew)) { context in
            let existing = try context.fetch(FetchDescriptor<SchemaV1.SDSession>())
                .first { $0.id == session.id }
            if let existing {
                context.delete(existing)
            }
            context.insert(GymCoreMapper.makeSessionModel(session))
            try GymCoreMapper.saveName(of: session, in: context)
            // The planned workout may have been deleted during the session.
            if let planned = snapshot.plannedWorkouts.first(where: { $0.id == plannedWorkoutId }) {
                try GymCoreMapper.savePlannedWorkout(
                    planned.completed(with: session),
                    in: context
                )
            }
            try context.save()
        }
        if lastError == nil, !session.isFreeWorkout {
            recentWorkoutLayouts.set(layout, of: session.id)
        }
    }

    /// Changes of a recent workout that its plan can take over. Nil when it followed the plan, was edited, or when the
    /// plan day changed since.
    func planUpdate(for session: WorkoutSession) -> PlanUpdate? {
        PlanUpdate.detect(
            planVersionId: session.planVersionId,
            trainingDayId: session.trainingDayId,
            workout: recentWorkoutLayouts.layout(of: session.id),
            plans: snapshot.plans
        )
    }

    /// Name of the planned workout or of the trained plan day, looked up in all plan versions, or a neutral title.
    func workoutTitle(for session: WorkoutSession) -> String {
        if let name = session.name {
            return name
        }
        if session.isFreeWorkout {
            return String(appLocalized: "Free workout")
        }
        return trainingDayName(session.trainingDayId) ?? String(appLocalized: "Workout")
    }

    /// Name of a plan day, looked up in all plan versions. Nil for free workouts and deleted plans.
    func trainingDayName(_ dayId: UUID?) -> String? {
        snapshot.plans.flatMap(\.versions).flatMap(\.days).first { $0.id == dayId }?.name
    }

    func deleteSession(id: UUID) {
        perform(.sessionDeleted(id)) { context in
            if let existing = try context.fetch(FetchDescriptor<SchemaV1.SDSession>())
                .first(where: { $0.id == id })
            {
                context.delete(existing)
                try GymCoreMapper.deleteSessionName(id, from: context)
                try context.save()
            }
        }
    }

    func deleteAllSessions() {
        perform(.allSessionsDeleted) { context in
            let sessions = try context.fetch(FetchDescriptor<SchemaV1.SDSession>())
            for session in sessions {
                context.delete(session)
            }
            try GymCoreMapper.deleteAllSessionNames(from: context)
            try context.save()
        }
    }

    // MARK: - Planned workouts

    /// Adds the workout or replaces the one with the same id.
    func savePlannedWorkout(_ workout: PlannedWorkout) {
        perform { context in
            try GymCoreMapper.savePlannedWorkout(workout, in: context)
            try context.save()
        }
    }

    /// Sessions that were logged with the workout stay.
    func deletePlannedWorkout(id: UUID) {
        perform { context in
            try GymCoreMapper.deletePlannedWorkouts([id], from: context)
            try context.save()
        }
    }

    // MARK: - Body weight

    /// Adds the entry or replaces the one with the same id.
    func saveBodyWeight(_ entry: BodyWeightEntry) {
        guard BodyWeightEntry.isValid(weight: entry.weight) else { return }
        let isNew = !snapshot.bodyWeights.contains { $0.id == entry.id }
        perform(.bodyWeightSaved(entry.id, isNew: isNew)) {
            try Self.replaceBodyWeights([entry], in: $0)
        }
    }

    /// Adds or replaces entries that were read from Apple Health, which does not count as a change by the user.
    func importBodyWeights(_ entries: [BodyWeightEntry]) {
        guard !entries.isEmpty else { return }
        perform { try Self.replaceBodyWeights(entries, in: $0) }
    }

    private static func replaceBodyWeights(_ entries: [BodyWeightEntry], in context: ModelContext)
        throws
    {
        try GymCoreMapper.deleteBodyWeights(Set(entries.map(\.id)), from: context)
        for entry in entries {
            context.insert(GymCoreMapper.makeBodyWeightModel(entry))
        }
        try context.save()
    }

    func deleteBodyWeight(id: UUID) {
        perform(.bodyWeightDeleted(id)) { context in
            try GymCoreMapper.deleteBodyWeights([id], from: context)
            try context.save()
        }
    }

    /// Not reported as a change, because the health store is only changed when the user asks for it.
    func deleteAllBodyWeights() {
        perform { context in
            for entry in try context.fetch(FetchDescriptor<SchemaV7.SDBodyWeightEntry>()) {
                context.delete(entry)
            }
            try context.save()
        }
    }

    /// Permanently removes all user data (sessions, plans, planned workouts, variants, exercises, gyms, body weights, and local media).
    func deleteAllData() {
        perform(.allDataDeleted) { context in
            for session in try context.fetch(FetchDescriptor<SchemaV1.SDSession>()) {
                context.delete(session)
            }
            try GymCoreMapper.deleteAllSessionNames(from: context)
            try GymCoreMapper.deleteAllPlans(from: context)
            try GymCoreMapper.deleteAllPlannedWorkouts(from: context)
            for variant in try context.fetch(FetchDescriptor<SchemaV1.SDVariant>()) {
                context.delete(variant)
            }
            for instructions in try context.fetch(FetchDescriptor<SchemaV3.SDVariantInstructions>())
            {
                context.delete(instructions)
            }
            for exercise in try context.fetch(FetchDescriptor<SchemaV1.SDExercise>()) {
                context.delete(exercise)
            }
            for rest in try context.fetch(FetchDescriptor<SchemaV11.SDExerciseRest>()) {
                context.delete(rest)
            }
            for gym in try context.fetch(FetchDescriptor<SchemaV1.SDGym>()) {
                context.delete(gym)
            }
            for unit in try context.fetch(FetchDescriptor<SchemaV5.SDGymWeightUnit>()) {
                context.delete(unit)
            }
            for gym in try context.fetch(FetchDescriptor<SchemaV10.SDInactiveGym>()) {
                context.delete(gym)
            }
            for plateSet in try context.fetch(FetchDescriptor<SchemaV6.SDPlateSet>()) {
                context.delete(plateSet)
            }
            for assignment in try context.fetch(FetchDescriptor<SchemaV6.SDPlateSetAssignment>()) {
                context.delete(assignment)
            }
            for name in try context.fetch(FetchDescriptor<SchemaV9.SDVariantName>()) {
                context.delete(name)
            }
            for mainImage in try context.fetch(FetchDescriptor<SchemaV12.SDMainImage>()) {
                context.delete(mainImage)
            }
            for loading in try context.fetch(FetchDescriptor<SchemaV6.SDVariantPlateLoading>()) {
                context.delete(loading)
            }
            for entry in try context.fetch(FetchDescriptor<SchemaV7.SDBodyWeightEntry>()) {
                context.delete(entry)
            }
            let settings = try GymCoreMapper.fetchOrCreateSettings(in: context)
            settings.activePlanId = nil
            settings.lastSelectedGymId = nil
            try context.save()
            LocalMediaStorage.deleteAll()
            offeredStandardExercises.reset()
            savePinnedVariants([])
            dataResetCount += 1
        }
    }

    // MARK: - Imports & Exports

    /// Previews what importing the backup `data` would add.
    func previewBackup(_ data: Data) throws -> BackupMergePreview {
        try BackupCodec.previewImport(
            data: data,
            existing: snapshot,
            standardExercises: .bundled,
            keepingVariantIds: Set(localMediaByVariant.keys)
        )
    }

    /// Merges strictly by id. Only standard exercises the user never touched give way to the incoming version.
    /// An id that `imported` contains twice is stored once, with its first entry.
    func mergeImportedSnapshot(_ imported: GymDataSnapshot) {
        let imported = imported.keepingFirstEntryOfEachId()
        let base = StandardExerciseCatalog.bundled.importBase(
            existing: snapshot,
            incoming: imported,
            keepingVariantIds: Set(localMediaByVariant.keys)
        )
        let adapted = imported.adaptingWeightUnit(to: snapshot)
        perform { context in
            try GymCoreMapper.removeExercisesAndVariants(
                missingIn: base,
                comparedTo: self.snapshot,
                from: context
            )
            try GymCoreMapper.mergeSnapshot(adapted, into: context, now: self.now())
        }
    }

    /// The photos and videos of a variant that exist on the device.
    func mediaFiles(of variantId: UUID) -> [VariantMediaFile] {
        (localMediaByVariant[variantId]?.localFilenames ?? [])
            .map(VariantMediaFile.init(stored:))
            .filter { $0.url != nil }
    }

    /// The main image of a variant, or nil if none is chosen or its file is missing.
    func mainImage(of variantId: UUID?) -> MainImage? {
        guard let variantId, let mainImage = localMediaByVariant[variantId]?.mainImage,
            LocalMediaStorage.url(for: mainImage.filename) != nil
        else { return nil }
        return mainImage
    }

    /// All photos and videos that exist on the device, in the order of the variants.
    var storedMediaFiles: [StoredMediaFile] {
        snapshot.variants.flatMap { variant in
            let media = localMediaByVariant[variant.id]
            return (media?.localFilenames ?? []).compactMap { filename in
                LocalMediaStorage.url(for: filename).map {
                    StoredMediaFile(
                        variantId: variant.id,
                        url: $0,
                        mainImage: media?.mainImage?.filename == filename
                            ? media?.mainImage?.crop : nil
                    )
                }
            }
        }
    }

    var storedMediaIds: Set<UUID> {
        Set(
            storedMediaFiles.compactMap {
                MediaBackupFile.id(ofStoredFile: $0.url.lastPathComponent)
            }
        )
    }

    /// Adds media files that are already in the media folder to their variants. A main image is only taken over by a
    /// variant without one. Returns the number of files whose variant exists; the others are left out.
    @discardableResult
    func attachMedia(_ filenamesByVariant: [UUID: [String]], mainImages: [UUID: MainImage] = [:])
        -> Int
    {
        var count = 0
        perform { context in
            for variant in try context.fetch(FetchDescriptor<SchemaV1.SDVariant>()) {
                let new = (filenamesByVariant[variant.id] ?? []).filter {
                    !variant.localMediaFilenames.contains($0)
                }
                variant.localMediaFilenames += new
                count += new.count
                if let mainImage = mainImages[variant.id], new.contains(mainImage.filename),
                    self.localMediaByVariant[variant.id]?.mainImage == nil
                {
                    try GymCoreMapper.saveMainImage(mainImage, ofVariant: variant.id, in: context)
                }
            }
            try context.save()
        }
        return lastError == nil ? count : 0
    }

    /// Imports a backup and the media that was unpacked from it. Returns the number of added media files, or nil
    /// when the import failed, which `lastError` explains.
    func importBackup(_ imported: GymDataSnapshot, media: UnpackedMediaBackup?) -> Int? {
        mergeImportedSnapshot(imported)
        guard lastError == nil else { return nil }
        guard let media else { return 0 }
        let variantIds = Set(snapshot.variants.map(\.id))
        var filenames: [UUID: [String]] = [:]
        var mainImages: [UUID: MainImage] = [:]
        for file in media.files where variantIds.contains(file.variantId) {
            if let filename = LocalMediaStorage.adopt(file, from: media.directory) {
                filenames[file.variantId, default: []].append(filename)
                if let crop = file.mainImage, mainImages[file.variantId] == nil {
                    mainImages[file.variantId] = MainImage(filename: filename, crop: crop)
                }
            }
        }
        let count = attachMedia(filenames, mainImages: mainImages)
        guard lastError == nil else {
            // A file that was on the device before is still in use.
            let stored = Set(localMediaByVariant.values.flatMap(\.localFilenames))
            filenames.values.joined().filter { !stored.contains($0) }
                .forEach(LocalMediaStorage.delete(filename:))
            return nil
        }
        return count
    }

    func exportBackupJSON() throws -> Data {
        try BackupCodec.export(snapshot: snapshot, exportedAt: now(), prettyPrinted: true)
    }

    // MARK: - Queries

    /// Working sets per session of `variantId`, see `workingSetHistory(ofVariant:onTrainingDay:)` in `GymCore`.
    func history(
        forVariant variantId: UUID,
        onTrainingDay trainingDayId: UUID?
    ) -> [[WorkoutSet]] {
        snapshot.sessions.workingSetHistory(ofVariant: variantId, onTrainingDay: trainingDayId)
    }

    /// Returns a convenient synthetic in-memory store for SwiftUI previews.
    static func makePreviewStore(populated: Bool = true) -> GymStore {
        let fixedNow = Date(timeIntervalSince1970: 1_797_836_400)  // 2026-12-21
        let container =
            (try? ModelContainerFactory.makeContainer(inMemory: true))
            ?? { fatalError("Unable to create in-memory preview container") }()
        let store = GymStore(modelContainer: container, now: { fixedNow })
        if populated {
            let gymA = Gym(name: "FitInn")
            let gymB = Gym(name: "McFit")
            let press = Exercise(
                name: "Chest Press",
                primaryMuscles: ["Chest"],
                secondaryMuscles: ["Triceps", "Front Delts"],
                description: "Controlled press through full range."
            )
            let row = Exercise(
                name: "Seated Cable Row",
                primaryMuscles: ["Back"],
                secondaryMuscles: ["Biceps"],
                description: "Pull to lower ribs with a steady torso."
            )
            let lateral = Exercise(
                name: "Cable Lateral Raise",
                primaryMuscles: ["Side Delts"],
                description: "Smooth raise to shoulder height."
            )
            let pressVariant = Variant(
                exerciseId: press.id,
                gymAvailability: .selectedGyms,
                gymIds: [gymA.id],
                equipment: "Plate Machine",
                weightKind: .absolute,
                weightStep: 2.5,
                settings: "Seat 4 · Handles wide"
            )
            let rowVariant = Variant(
                exerciseId: row.id,
                gymAvailability: .allGyms,
                equipment: "Cable",
                weightKind: .absolute,
                weightStep: 5.0,
                settings: "V-handle"
            )
            let lateralVariant = Variant(
                exerciseId: lateral.id,
                gymAvailability: .allGyms,
                equipment: "Cable",
                weightKind: .absolute,
                weightStep: 1.25
            )
            let pushDay = TrainingDay(
                name: "Push",
                exercises: [
                    PlanExercise(
                        exerciseId: press.id,
                        sets: 3,
                        repRange: .hypertrophy,
                        restSeconds: 120
                    ),
                    PlanExercise(
                        exerciseId: lateral.id,
                        sets: 3,
                        repRange: .endurance,
                        restSeconds: 60
                    ),
                ]
            )
            let pullDay = TrainingDay(
                name: "Pull",
                exercises: [
                    PlanExercise(
                        exerciseId: row.id,
                        sets: 3,
                        repRange: .hypertrophy,
                        restSeconds: 90
                    )
                ]
            )
            let version = PlanVersion(
                createdAt: fixedNow.addingTimeInterval(-14 * 86_400),
                reason: "Initial plan",
                days: [pushDay, pullDay]
            )
            let plan = Plan(name: "Push / Pull", versions: [version])
            let session = WorkoutSession(
                planVersionId: version.id,
                trainingDayId: pullDay.id,
                gymId: gymA.id,
                startedAt: fixedNow.addingTimeInterval(-2 * 86_400),
                durationSeconds: 3180,
                exercises: [
                    SessionExercise(
                        variantId: rowVariant.id,
                        sets: [
                            WorkoutSet(type: .warmUp, weight: 30, reps: 8),
                            WorkoutSet(type: .working, weight: 55, reps: 10),
                            WorkoutSet(type: .working, weight: 55, reps: 10),
                            WorkoutSet(type: .working, weight: 55, reps: 9),
                        ]
                    )
                ]
            )
            store.mergeImportedSnapshot(
                GymDataSnapshot(
                    weightUnit: .kg,
                    gyms: [gymA, gymB],
                    exercises: [press, row, lateral],
                    variants: [pressVariant, rowVariant, lateralVariant],
                    plans: [plan],
                    sessions: [session]
                )
            )
            store.setLastSelectedGym(gymA.id)
            store.setActivePlan(plan.id)
        }
        return store
    }

    // MARK: - Private helper

    /// `change` is reported after the work succeeded. Returns whether it did.
    @discardableResult
    private func perform(
        _ change: GymStoreChange? = nil,
        _ work: (ModelContext) throws -> Void
    ) -> Bool {
        let context = modelContainer.mainContext
        do {
            try work(context)
            reload()
        } catch {
            lastError = error.localizedDescription
            return false
        }
        if let change {
            forgetLayouts(after: change)
            onChange?(change)
        }
        return true
    }

    private func forgetLayouts(after change: GymStoreChange) {
        switch change {
        case .sessionSaved(let id, _), .sessionDeleted(let id):
            recentWorkoutLayouts.set([], of: id)
        case .allSessionsDeleted, .allDataDeleted:
            recentWorkoutLayouts.removeAll()
        case .bodyWeightSaved, .bodyWeightDeleted:
            break
        }
    }
}
