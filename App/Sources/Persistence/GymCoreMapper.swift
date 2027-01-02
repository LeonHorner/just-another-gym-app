import Foundation
import GymCore
import SwiftData

/// Metadata attached to a variant that lives only in the local iOS app store (not in `GymCore`).
struct VariantLocalMedia: Equatable, Sendable {
    var localFilenames: [String]
    /// One of `localFilenames`, or nil without a choice.
    var mainImage: MainImage?
}

/// Bidirectional `@MainActor` mapper between SwiftData `SchemaV1` models and `GymCore` value types.
@MainActor
enum GymCoreMapper {
    // MARK: - Reading SwiftData -> GymCore

    static func loadSnapshot(from context: ModelContext) throws -> GymDataSnapshot {
        let settings = try fetchOrCreateSettings(in: context)
        let unit = WeightUnit(rawValue: settings.weightUnitRaw) ?? .kg

        let gymUnits = Dictionary(
            try context.fetch(FetchDescriptor<SchemaV5.SDGymWeightUnit>()).map {
                ($0.gymId, $0.weightUnitRaw)
            },
            uniquingKeysWith: { first, _ in first }
        )
        let inactiveGymIds = Set(
            try context.fetch(FetchDescriptor<SchemaV10.SDInactiveGym>()).map(\.gymId)
        )
        let gyms = try context.fetch(
            FetchDescriptor<SchemaV1.SDGym>(sortBy: [SortDescriptor(\.createdAt)])
        )
        .map {
            Gym(
                id: $0.id,
                name: $0.name,
                weightUnit: gymUnits[$0.id].flatMap(WeightUnit.init(rawValue:)),
                isInactive: inactiveGymIds.contains($0.id)
            )
        }
        let gymsWithPlates = try addPlates(to: gyms, from: context)

        let defaultRests = Dictionary(
            try context.fetch(FetchDescriptor<SchemaV11.SDExerciseRest>()).map {
                ($0.exerciseId, $0.seconds)
            },
            uniquingKeysWith: { first, _ in first }
        )
        let exercises = try context.fetch(
            FetchDescriptor<SchemaV1.SDExercise>(sortBy: [SortDescriptor(\.name)])
        )
        .map {
            Exercise(
                id: $0.id,
                name: $0.name,
                primaryMuscles: $0.primaryMuscles,
                secondaryMuscles: $0.secondaryMuscles,
                description: $0.exerciseDescription,
                defaultRestSeconds: defaultRests[$0.id]
            )
        }

        let instructions = Dictionary(
            try context.fetch(FetchDescriptor<SchemaV3.SDVariantInstructions>()).map {
                ($0.variantId, $0)
            },
            uniquingKeysWith: { first, _ in first }
        )
        let plateLoadings = Dictionary(
            try context.fetch(FetchDescriptor<SchemaV6.SDVariantPlateLoading>()).map {
                ($0.variantId, $0.plateLoadingRaw)
            },
            uniquingKeysWith: { first, _ in first }
        )
        let names = Dictionary(
            try context.fetch(FetchDescriptor<SchemaV9.SDVariantName>()).map {
                ($0.variantId, $0.name)
            },
            uniquingKeysWith: { first, _ in first }
        )
        let variants = try context.fetch(
            FetchDescriptor<SchemaV1.SDVariant>(sortBy: [SortDescriptor(\.equipment)])
        )
        .map { model in
            Variant(
                id: model.id,
                exerciseId: model.exerciseId,
                gymAvailability: GymAvailability(rawValue: model.gymAvailabilityRaw)
                    ?? .selectedGyms,
                gymIds: model.gymIds,
                equipment: model.equipment,
                weightKind: WeightKind(rawValue: model.weightKindRaw) ?? .absolute,
                weightStep: model.weightStep,
                baseWeight: model.baseWeight,
                availableWeights: model.availableWeights,
                settings: model.settings,
                externalVideoURL: model.externalVideoURLString.flatMap(URL.init(string:)),
                setup: instructions[model.id]?.setup,
                execution: instructions[model.id]?.execution,
                plateLoading: plateLoadings[model.id].flatMap(PlateLoading.init(rawValue:)),
                name: names[model.id]
            )
        }

        let planModels = try context.fetch(
            FetchDescriptor<SchemaV1.SDPlan>(sortBy: [SortDescriptor(\.name)])
        )
        let skips = try context.fetch(
            FetchDescriptor<SchemaV2.SDSkippedTrainingDay>(sortBy: [SortDescriptor(\.skippedAt)])
        )
        let skipsByPlan = Dictionary(grouping: skips, by: \.planId)
        let durations = Dictionary(
            try context.fetch(FetchDescriptor<SchemaV4.SDPlanDuration>()).map {
                ($0.planId, $0.cycles)
            },
            uniquingKeysWith: { first, _ in first }
        )
        let warmUpSets = Dictionary(
            try context.fetch(FetchDescriptor<SchemaV8.SDPlannedWarmUp>()).map {
                ($0.planExerciseId, $0.sets)
            },
            uniquingKeysWith: { first, _ in first }
        )
        let plans = planModels.map {
            mapPlan(
                $0,
                skippedDays: skipsByPlan[$0.id] ?? [],
                durationCycles: durations[$0.id],
                warmUpSets: warmUpSets
            )
        }

        let sessionModels = try context.fetch(
            FetchDescriptor<SchemaV1.SDSession>(sortBy: [SortDescriptor(\.startedAt)])
        )
        let sessionNames = try sessionNames(from: context)
        let sessions = sessionModels.map { mapSession($0, name: sessionNames[$0.id]) }

        let bodyWeights = try context.fetch(
            FetchDescriptor<SchemaV7.SDBodyWeightEntry>(sortBy: [SortDescriptor(\.measuredAt)])
        )
        .map {
            BodyWeightEntry(
                id: $0.id,
                measuredAt: $0.measuredAt,
                weight: $0.weight,
                source: $0.sourceRaw.flatMap(BodyWeightSource.init(rawValue:))
            )
        }

        return GymDataSnapshot(
            weightUnit: unit,
            gyms: gymsWithPlates,
            exercises: exercises,
            variants: variants,
            plans: plans,
            sessions: sessions,
            bodyWeights: bodyWeights,
            plannedWorkouts: try loadPlannedWorkouts(from: context)
        )
    }

    private static func addPlates(to gyms: [Gym], from context: ModelContext) throws -> [Gym] {
        let sets = Dictionary(
            grouping: try context.fetch(
                FetchDescriptor<SchemaV6.SDPlateSet>(sortBy: [SortDescriptor(\.orderIndex)])
            ),
            by: \.gymId
        )
        let assignments = Dictionary(
            grouping: try context.fetch(FetchDescriptor<SchemaV6.SDPlateSetAssignment>()),
            by: \.gymId
        )
        return gyms.map { gym in
            var gym = gym
            let models = sets[gym.id] ?? []
            gym.plateSets = models.map { model in
                let plates = zip(model.plateWeights, model.plateCounts).map {
                    Plate(weight: $0, count: $1 > 0 ? $1 : nil)
                }
                return PlateSet(id: model.id, name: model.name, plates: plates)
            }
            gym.defaultPlateSetId = models.first(where: \.isDefault)?.id
            gym.plateSetAssignments = (assignments[gym.id] ?? []).map {
                PlateSetAssignment(variantId: $0.variantId, plateSetId: $0.plateSetId)
            }
            return gym
        }
    }

    static func loadLocalMedia(from context: ModelContext) throws -> [UUID: VariantLocalMedia] {
        let variants = try context.fetch(FetchDescriptor<SchemaV1.SDVariant>())
        let mainImages = Dictionary(
            try context.fetch(FetchDescriptor<SchemaV12.SDMainImage>()).map {
                (
                    $0.variantId,
                    MainImage(
                        filename: $0.filename,
                        crop: ImageCrop(
                            zoom: $0.zoom,
                            centerX: $0.centerX,
                            centerY: $0.centerY
                        )
                    )
                )
            },
            uniquingKeysWith: { first, _ in first }
        )
        var result: [UUID: VariantLocalMedia] = [:]
        for variant in variants where !variant.localMediaFilenames.isEmpty {
            result[variant.id] = VariantLocalMedia(
                localFilenames: variant.localMediaFilenames,
                mainImage: mainImages[variant.id].flatMap {
                    variant.localMediaFilenames.contains($0.filename) ? $0 : nil
                }
            )
        }
        return result
    }

    static func fetchOrCreateSettings(in context: ModelContext) throws -> SchemaV1.SDAppSettings {
        let existing = try context.fetch(FetchDescriptor<SchemaV1.SDAppSettings>())
        if let first = existing.first {
            return first
        }
        let created = SchemaV1.SDAppSettings()
        context.insert(created)
        try context.save()
        return created
    }

    private static func mapPlan(
        _ model: SchemaV1.SDPlan,
        skippedDays: [SchemaV2.SDSkippedTrainingDay],
        durationCycles: Int?,
        warmUpSets: [UUID: Int]
    ) -> Plan {
        let sortedVersions = model.versions.sorted { $0.orderIndex < $1.orderIndex }
        let versions = sortedVersions.map { version -> PlanVersion in
            let sortedDays = version.days.sorted { $0.orderIndex < $1.orderIndex }
            let days = sortedDays.map { day -> TrainingDay in
                let sortedExercises = day.exercises.sorted { $0.orderIndex < $1.orderIndex }
                let exercises = sortedExercises.map { ex in
                    PlanExercise(
                        exerciseId: ex.exerciseId,
                        sets: ex.sets,
                        repRange: RepRange(
                            min: max(1, ex.repMin),
                            max: max(max(1, ex.repMin), ex.repMax)
                        ),
                        restSeconds: ex.restSeconds,
                        supersetGroup: ex.supersetGroup,
                        note: ex.note,
                        warmUpSets: warmUpSets[ex.id] ?? 0
                    )
                }
                return TrainingDay(id: day.id, name: day.name, exercises: exercises)
            }
            return PlanVersion(
                id: version.id,
                createdAt: version.createdAt,
                reason: version.reason,
                days: days
            )
        }
        return Plan(
            id: model.id,
            name: model.name,
            versions: versions,
            skippedDays: skippedDays.map {
                SkippedTrainingDay(
                    id: $0.id,
                    trainingDayId: $0.trainingDayId,
                    skippedAt: $0.skippedAt
                )
            },
            durationCycles: durationCycles
        )
    }

    private static func mapSession(_ model: SchemaV1.SDSession, name: String?)
        -> WorkoutSession
    {
        let sortedExercises = model.exercises.sorted { $0.orderIndex < $1.orderIndex }
        let exercises = sortedExercises.map { ex -> SessionExercise in
            let sortedSets = ex.sets.sorted { $0.orderIndex < $1.orderIndex }
            let sets = sortedSets.map { set in
                WorkoutSet(
                    type: SetType(rawValue: set.typeRaw) ?? .working,
                    weight: set.weight,
                    reps: set.reps,
                    distanceMeters: set.distanceMeters,
                    durationSeconds: set.durationSeconds,
                    rir: set.rir
                )
            }
            return SessionExercise(
                variantId: ex.variantId,
                supersetGroup: ex.supersetGroup,
                note: ex.note,
                sets: sets
            )
        }
        return WorkoutSession(
            id: model.id,
            planVersionId: model.planVersionId,
            trainingDayId: model.trainingDayId,
            gymId: model.gymId,
            name: name,
            startedAt: model.startedAt,
            durationSeconds: model.durationSeconds,
            exercises: exercises
        )
    }

    // MARK: - Writing GymCore -> SwiftData (UUID-based upsert / full sync)

    static func makeSkippedDayModel(_ skip: SkippedTrainingDay, planId: UUID)
        -> SchemaV2.SDSkippedTrainingDay
    {
        SchemaV2.SDSkippedTrainingDay(
            id: skip.id,
            planId: planId,
            trainingDayId: skip.trainingDayId,
            skippedAt: skip.skippedAt
        )
    }

    /// Stores the planned number of cycles, or removes it with nil. The caller saves.
    static func saveDuration(_ cycles: Int?, ofPlan planId: UUID, in context: ModelContext) throws {
        for model in try context.fetch(FetchDescriptor<SchemaV4.SDPlanDuration>())
        where model.planId == planId {
            context.delete(model)
        }
        if let cycles {
            context.insert(SchemaV4.SDPlanDuration(planId: planId, cycles: cycles))
        }
    }

    /// Stores the planned warm-up sets of a new plan version, which `model` was made from. The caller saves.
    static func insertWarmUps(
        of version: PlanVersion,
        storedAs model: SchemaV1.SDPlanVersion,
        planId: UUID,
        in context: ModelContext
    ) {
        for day in model.days {
            for exercise in day.exercises {
                let sets = version.days[day.orderIndex].exercises[exercise.orderIndex].warmUpSets
                guard sets > 0 else { continue }
                context.insert(
                    SchemaV8.SDPlannedWarmUp(
                        planId: planId,
                        planExerciseId: exercise.id,
                        sets: sets
                    )
                )
            }
        }
    }

    /// Stores a new plan with everything that belongs to it. The caller saves.
    static func insertPlan(_ plan: Plan, in context: ModelContext) throws {
        let model = makePlanModel(plan)
        context.insert(model)
        for version in model.versions {
            insertWarmUps(
                of: plan.versions[version.orderIndex],
                storedAs: version,
                planId: plan.id,
                in: context
            )
        }
        for skip in plan.skippedDays {
            context.insert(makeSkippedDayModel(skip, planId: plan.id))
        }
        try saveDuration(plan.durationCycles, ofPlan: plan.id, in: context)
    }

    /// Removes what a deleted plan stored besides its own model. The caller saves.
    static func deleteDetails(ofPlan planId: UUID, from context: ModelContext) throws {
        for skip in try context.fetch(FetchDescriptor<SchemaV2.SDSkippedTrainingDay>())
        where skip.planId == planId {
            context.delete(skip)
        }
        try saveDuration(nil, ofPlan: planId, in: context)
        for warmUp in try context.fetch(FetchDescriptor<SchemaV8.SDPlannedWarmUp>())
        where warmUp.planId == planId {
            context.delete(warmUp)
        }
    }

    /// Removes all plans with everything that belongs to them. The caller saves.
    static func deleteAllPlans(from context: ModelContext) throws {
        for plan in try context.fetch(FetchDescriptor<SchemaV1.SDPlan>()) {
            context.delete(plan)
        }
        for skip in try context.fetch(FetchDescriptor<SchemaV2.SDSkippedTrainingDay>()) {
            context.delete(skip)
        }
        for duration in try context.fetch(FetchDescriptor<SchemaV4.SDPlanDuration>()) {
            context.delete(duration)
        }
        for warmUp in try context.fetch(FetchDescriptor<SchemaV8.SDPlannedWarmUp>()) {
            context.delete(warmUp)
        }
    }

    /// Stores the own unit of the gym, or removes it with nil. The caller saves.
    static func saveWeightUnit(_ unit: WeightUnit?, ofGym gymId: UUID, in context: ModelContext)
        throws
    {
        for model in try context.fetch(FetchDescriptor<SchemaV5.SDGymWeightUnit>())
        where model.gymId == gymId {
            context.delete(model)
        }
        if let unit {
            context.insert(SchemaV5.SDGymWeightUnit(gymId: gymId, weightUnitRaw: unit.rawValue))
        }
    }

    /// Stores whether the gym is inactive. The caller saves.
    static func saveInactive(_ isInactive: Bool, ofGym gymId: UUID, in context: ModelContext) throws
    {
        for model in try context.fetch(FetchDescriptor<SchemaV10.SDInactiveGym>())
        where model.gymId == gymId {
            context.delete(model)
        }
        if isInactive {
            context.insert(SchemaV10.SDInactiveGym(gymId: gymId))
        }
    }

    /// Stores the default rest of the exercise, or removes it with nil. The caller saves.
    static func saveDefaultRest(
        _ seconds: Int?,
        ofExercise exerciseId: UUID,
        in context: ModelContext
    ) throws {
        try deleteDefaultRests(ofExercises: [exerciseId], from: context)
        if let seconds {
            context.insert(SchemaV11.SDExerciseRest(exerciseId: exerciseId, seconds: seconds))
        }
    }

    /// The caller saves.
    static func deleteDefaultRests(ofExercises exerciseIds: Set<UUID>, from context: ModelContext)
        throws
    {
        for model in try context.fetch(FetchDescriptor<SchemaV11.SDExerciseRest>())
        where exerciseIds.contains(model.exerciseId) {
            context.delete(model)
        }
    }

    /// Stores the plate sets of the gym and their assignments in place of the former ones. The caller saves.
    static func savePlates(of gym: Gym, in context: ModelContext) throws {
        try deletePlates(ofGym: gym.id, from: context)
        for (index, plateSet) in gym.plateSets.enumerated() {
            context.insert(
                SchemaV6.SDPlateSet(
                    id: plateSet.id,
                    gymId: gym.id,
                    orderIndex: index,
                    name: plateSet.name,
                    isDefault: plateSet.id == gym.defaultPlateSetId,
                    plateWeights: plateSet.plates.map(\.weight),
                    plateCounts: plateSet.plates.map { $0.count ?? 0 }
                )
            )
        }
        for assignment in gym.plateSetAssignments {
            context.insert(
                SchemaV6.SDPlateSetAssignment(
                    gymId: gym.id,
                    variantId: assignment.variantId,
                    plateSetId: assignment.plateSetId
                )
            )
        }
    }

    /// The caller saves.
    static func deletePlates(ofGym gymId: UUID, from context: ModelContext) throws {
        for model in try context.fetch(FetchDescriptor<SchemaV6.SDPlateSet>())
        where model.gymId == gymId {
            context.delete(model)
        }
        for model in try context.fetch(FetchDescriptor<SchemaV6.SDPlateSetAssignment>())
        where model.gymId == gymId {
            context.delete(model)
        }
    }

    /// Stores where the plates of the variant go, or removes it without the plate calculator. The caller saves.
    static func savePlateLoading(of variant: Variant, in context: ModelContext) throws {
        try deletePlateLoadings(ofVariants: [variant.id], from: context)
        if let loading = variant.plateLoading {
            context.insert(
                SchemaV6.SDVariantPlateLoading(
                    variantId: variant.id,
                    plateLoadingRaw: loading.rawValue
                )
            )
        }
    }

    /// The caller saves.
    static func deletePlateLoadings(ofVariants variantIds: Set<UUID>, from context: ModelContext)
        throws
    {
        for model in try context.fetch(FetchDescriptor<SchemaV6.SDVariantPlateLoading>())
        where variantIds.contains(model.variantId) {
            context.delete(model)
        }
    }

    /// Creates or changes the variant with everything stored besides its own model. Without `localMediaFilenames` its
    /// photos, videos and main image stay. The caller saves.
    static func saveVariant(
        _ variant: Variant,
        localMediaFilenames: [String]?,
        mainImage: MainImage? = nil,
        in context: ModelContext
    ) throws {
        let existing = try context.fetch(FetchDescriptor<SchemaV1.SDVariant>())
            .first { $0.id == variant.id }
        if let existing {
            existing.exerciseId = variant.exerciseId
            existing.gymAvailabilityRaw = variant.gymAvailability.rawValue
            existing.gymIds = variant.gymIds
            existing.equipment = variant.equipment
            existing.weightKindRaw = variant.weightKind.rawValue
            existing.weightStep = variant.weightStep
            existing.baseWeight = variant.baseWeight
            existing.availableWeights = variant.availableWeights
            existing.settings = variant.settings
            existing.externalVideoURLString = variant.externalVideoURL?.absoluteString
            if let localMediaFilenames {
                existing.localMediaFilenames = localMediaFilenames
            }
        } else {
            context.insert(
                SchemaV1.SDVariant(
                    id: variant.id,
                    exerciseId: variant.exerciseId,
                    gymAvailabilityRaw: variant.gymAvailability.rawValue,
                    gymIds: variant.gymIds,
                    equipment: variant.equipment,
                    weightKindRaw: variant.weightKind.rawValue,
                    weightStep: variant.weightStep,
                    baseWeight: variant.baseWeight,
                    availableWeights: variant.availableWeights,
                    settings: variant.settings,
                    externalVideoURLString: variant.externalVideoURL?.absoluteString,
                    localMediaFilenames: localMediaFilenames ?? []
                )
            )
        }
        try saveInstructions(of: variant, in: context)
        try savePlateLoading(of: variant, in: context)
        try saveName(of: variant, in: context)
        if localMediaFilenames != nil {
            try saveMainImage(mainImage, ofVariant: variant.id, in: context)
        }
    }

    /// Stores the main image of the variant, or removes it with nil. The caller saves.
    static func saveMainImage(
        _ mainImage: MainImage?,
        ofVariant variantId: UUID,
        in context: ModelContext
    ) throws {
        try deleteMainImages(ofVariants: [variantId], from: context)
        if let mainImage {
            context.insert(
                SchemaV12.SDMainImage(
                    variantId: variantId,
                    filename: mainImage.filename,
                    zoom: mainImage.crop.zoom,
                    centerX: mainImage.crop.centerX,
                    centerY: mainImage.crop.centerY
                )
            )
        }
    }

    /// The caller saves.
    static func deleteMainImages(ofVariants variantIds: Set<UUID>, from context: ModelContext)
        throws
    {
        for model in try context.fetch(FetchDescriptor<SchemaV12.SDMainImage>())
        where variantIds.contains(model.variantId) {
            context.delete(model)
        }
    }

    /// Stores the name of the variant, or removes it without one. The caller saves.
    static func saveName(of variant: Variant, in context: ModelContext) throws {
        try deleteNames(ofVariants: [variant.id], from: context)
        if let name = variant.name {
            context.insert(SchemaV9.SDVariantName(variantId: variant.id, name: name))
        }
    }

    /// The caller saves.
    static func deleteNames(ofVariants variantIds: Set<UUID>, from context: ModelContext) throws {
        for model in try context.fetch(FetchDescriptor<SchemaV9.SDVariantName>())
        where variantIds.contains(model.variantId) {
            context.delete(model)
        }
    }

    /// Removes what deleted variants stored besides their own model. The caller saves.
    static func deleteDetails(ofVariants variantIds: Set<UUID>, from context: ModelContext) throws {
        try deleteInstructions(ofVariants: variantIds, from: context)
        try deletePlateLoadings(ofVariants: variantIds, from: context)
        try deleteNames(ofVariants: variantIds, from: context)
        try deleteMainImages(ofVariants: variantIds, from: context)
        for model in try context.fetch(FetchDescriptor<SchemaV6.SDPlateSetAssignment>())
        where variantIds.contains(model.variantId) {
            context.delete(model)
        }
    }

    static func makeBodyWeightModel(_ entry: BodyWeightEntry) -> SchemaV7.SDBodyWeightEntry {
        SchemaV7.SDBodyWeightEntry(
            id: entry.id,
            measuredAt: entry.measuredAt,
            weight: entry.weight,
            sourceRaw: entry.source?.rawValue
        )
    }

    /// The caller saves.
    static func deleteBodyWeights(_ ids: Set<UUID>, from context: ModelContext) throws {
        for model in try context.fetch(FetchDescriptor<SchemaV7.SDBodyWeightEntry>())
        where ids.contains(model.id) {
            context.delete(model)
        }
    }

    static func makeExerciseModel(_ exercise: Exercise) -> SchemaV1.SDExercise {
        SchemaV1.SDExercise(
            id: exercise.id,
            name: exercise.name,
            primaryMuscles: exercise.primaryMuscles,
            secondaryMuscles: exercise.secondaryMuscles,
            exerciseDescription: exercise.description
        )
    }

    static func makeVariantModel(_ variant: Variant) -> SchemaV1.SDVariant {
        SchemaV1.SDVariant(
            id: variant.id,
            exerciseId: variant.exerciseId,
            gymAvailabilityRaw: variant.gymAvailability.rawValue,
            gymIds: variant.gymIds,
            equipment: variant.equipment,
            weightKindRaw: variant.weightKind.rawValue,
            weightStep: variant.weightStep,
            baseWeight: variant.baseWeight,
            availableWeights: variant.availableWeights,
            settings: variant.settings,
            externalVideoURLString: variant.externalVideoURL?.absoluteString
        )
    }

    /// Stores the own texts of `variant`, or removes them when it has none. The caller saves.
    static func saveInstructions(of variant: Variant, in context: ModelContext) throws {
        try deleteInstructions(ofVariants: [variant.id], from: context)
        if variant.setup != nil || variant.execution != nil {
            context.insert(
                SchemaV3.SDVariantInstructions(
                    variantId: variant.id,
                    setup: variant.setup,
                    execution: variant.execution
                )
            )
        }
    }

    /// The caller saves.
    static func deleteInstructions(ofVariants variantIds: Set<UUID>, from context: ModelContext)
        throws
    {
        for model in try context.fetch(FetchDescriptor<SchemaV3.SDVariantInstructions>())
        where variantIds.contains(model.variantId) {
            context.delete(model)
        }
    }

    static func makePlanModel(_ plan: Plan) -> SchemaV1.SDPlan {
        let versions = plan.versions.enumerated().map { vIndex, version in
            makePlanVersionModel(version, orderIndex: vIndex)
        }
        return SchemaV1.SDPlan(id: plan.id, name: plan.name, versions: versions)
    }

    static func makePlanVersionModel(_ version: PlanVersion, orderIndex: Int)
        -> SchemaV1.SDPlanVersion
    {
        let days = version.days.enumerated().map { dIndex, day -> SchemaV1.SDTrainingDay in
            let exercises = day.exercises.enumerated().map { eIndex, ex in
                SchemaV1.SDPlanExercise(
                    orderIndex: eIndex,
                    exerciseId: ex.exerciseId,
                    sets: ex.sets,
                    repMin: ex.repRange.min,
                    repMax: ex.repRange.max,
                    restSeconds: ex.restSeconds,
                    supersetGroup: ex.supersetGroup,
                    note: ex.note
                )
            }
            return SchemaV1.SDTrainingDay(
                id: day.id,
                orderIndex: dIndex,
                name: day.name,
                exercises: exercises
            )
        }
        return SchemaV1.SDPlanVersion(
            id: version.id,
            orderIndex: orderIndex,
            createdAt: version.createdAt,
            reason: version.reason,
            days: days
        )
    }

    static func makeSessionModel(_ session: WorkoutSession) -> SchemaV1.SDSession {
        let exercises = session.exercises.enumerated().map {
            eIndex,
            ex -> SchemaV1.SDSessionExercise in
            let sets = ex.sets.enumerated().map { sIndex, set in
                SchemaV1.SDWorkoutSet(
                    orderIndex: sIndex,
                    typeRaw: set.type.rawValue,
                    weight: set.weight,
                    reps: set.reps,
                    distanceMeters: set.distanceMeters,
                    durationSeconds: set.durationSeconds,
                    rir: set.rir
                )
            }
            return SchemaV1.SDSessionExercise(
                orderIndex: eIndex,
                variantId: ex.variantId,
                supersetGroup: ex.supersetGroup,
                note: ex.note,
                sets: sets
            )
        }
        return SchemaV1.SDSession(
            id: session.id,
            planVersionId: session.planVersionId,
            trainingDayId: session.trainingDayId,
            gymId: session.gymId,
            startedAt: session.startedAt,
            durationSeconds: session.durationSeconds,
            exercises: exercises
        )
    }

    /// Deletes the exercises and variants of `current` that `base` no longer contains. The caller saves.
    static func removeExercisesAndVariants(
        missingIn base: GymDataSnapshot,
        comparedTo current: GymDataSnapshot,
        from context: ModelContext
    ) throws {
        let exerciseIds = Set(current.exercises.map(\.id)).subtracting(base.exercises.map(\.id))
        for model in try context.fetch(FetchDescriptor<SchemaV1.SDExercise>())
        where exerciseIds.contains(model.id) {
            context.delete(model)
        }
        try deleteDefaultRests(ofExercises: exerciseIds, from: context)
        let variantIds = Set(current.variants.map(\.id)).subtracting(base.variants.map(\.id))
        for model in try context.fetch(FetchDescriptor<SchemaV1.SDVariant>())
        where variantIds.contains(model.id) {
            context.delete(model)
        }
        try deleteInstructions(ofVariants: variantIds, from: context)
        try deletePlateLoadings(ofVariants: variantIds, from: context)
        try deleteNames(ofVariants: variantIds, from: context)
        try deleteMainImages(ofVariants: variantIds, from: context)
    }

    /// Merges a `GymDataSnapshot` into the context strictly by UUID (never overwriting existing records by name).
    static func mergeSnapshot(
        _ snapshot: GymDataSnapshot,
        into context: ModelContext,
        now: Date
    ) throws {
        let existingGymIds = Set(try context.fetch(FetchDescriptor<SchemaV1.SDGym>()).map(\.id))
        for (idx, gym) in snapshot.gyms.enumerated() where !existingGymIds.contains(gym.id) {
            context.insert(
                SchemaV1.SDGym(
                    id: gym.id,
                    name: gym.name,
                    createdAt: now.addingTimeInterval(Double(idx))
                )
            )
            try saveWeightUnit(gym.weightUnit, ofGym: gym.id, in: context)
            try saveInactive(gym.isInactive, ofGym: gym.id, in: context)
            try savePlates(of: gym, in: context)
        }

        let existingExerciseIds = Set(
            try context.fetch(FetchDescriptor<SchemaV1.SDExercise>()).map(\.id)
        )
        for ex in snapshot.exercises where !existingExerciseIds.contains(ex.id) {
            context.insert(makeExerciseModel(ex))
            if ex.defaultRestSeconds != nil {
                try saveDefaultRest(ex.defaultRestSeconds, ofExercise: ex.id, in: context)
            }
        }

        let existingVariantIds = Set(
            try context.fetch(FetchDescriptor<SchemaV1.SDVariant>()).map(\.id)
        )
        for variant in snapshot.variants where !existingVariantIds.contains(variant.id) {
            context.insert(makeVariantModel(variant))
            if variant.setup != nil || variant.execution != nil {
                try saveInstructions(of: variant, in: context)
            }
            if variant.plateLoading != nil {
                try savePlateLoading(of: variant, in: context)
            }
            if variant.name != nil {
                try saveName(of: variant, in: context)
            }
        }

        let existingPlanIds = Set(try context.fetch(FetchDescriptor<SchemaV1.SDPlan>()).map(\.id))
        for plan in snapshot.plans where !existingPlanIds.contains(plan.id) {
            try insertPlan(plan, in: context)
        }

        let existingSessionIds = Set(
            try context.fetch(FetchDescriptor<SchemaV1.SDSession>()).map(\.id)
        )
        for session in snapshot.sessions where !existingSessionIds.contains(session.id) {
            context.insert(makeSessionModel(session))
            if session.name != nil {
                try saveName(of: session, in: context)
            }
        }

        let existingBodyWeightIds = Set(
            try context.fetch(FetchDescriptor<SchemaV7.SDBodyWeightEntry>()).map(\.id)
        )
        for entry in snapshot.bodyWeights where !existingBodyWeightIds.contains(entry.id) {
            context.insert(makeBodyWeightModel(entry))
        }

        let existingPlannedWorkoutIds = Set(
            try context.fetch(FetchDescriptor<SchemaV13.SDPlannedWorkout>()).map(\.id)
        )
        for workout in snapshot.plannedWorkouts
        where !existingPlannedWorkoutIds.contains(workout.id) {
            try savePlannedWorkout(workout, in: context)
        }

        let settings = try fetchOrCreateSettings(in: context)
        settings.weightUnitRaw = snapshot.weightUnit.rawValue
        if existingPlanIds.isEmpty {
            settings.activePlanId = snapshot.plans.newest?.id
        }

        try context.save()
    }
}
