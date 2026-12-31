import Foundation

/// A physical training location.
public struct Gym: Codable, Sendable, Equatable, Identifiable, Hashable {
    public let id: UUID
    public var name: String
    /// Whether the user no longer trains here. It is not offered for new workouts, its data stays.
    public var isInactive: Bool
    /// Unit of the equipment in this gym, or nil to follow the default unit.
    public var weightUnit: WeightUnit?
    public var plateSets: [PlateSet]
    /// The plate set for variants without their own one. See `defaultPlateSet`.
    public var defaultPlateSetId: UUID?
    public var plateSetAssignments: [PlateSetAssignment]

    public init(
        id: UUID = UUID(),
        name: String,
        weightUnit: WeightUnit? = nil,
        plateSets: [PlateSet] = [],
        defaultPlateSetId: UUID? = nil,
        plateSetAssignments: [PlateSetAssignment] = [],
        isInactive: Bool = false
    ) {
        self.id = id
        self.name = name
        self.isInactive = isInactive
        self.weightUnit = weightUnit
        self.plateSets = plateSets
        self.defaultPlateSetId = defaultPlateSetId
        self.plateSetAssignments = plateSetAssignments
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        isInactive = try container.decodeIfPresent(Bool.self, forKey: .isInactive) ?? false
        weightUnit = try container.decodeIfPresent(WeightUnit.self, forKey: .weightUnit)
        plateSets = try container.decodeIfPresent([PlateSet].self, forKey: .plateSets) ?? []
        defaultPlateSetId = try container.decodeIfPresent(UUID.self, forKey: .defaultPlateSetId)
        plateSetAssignments =
            try container.decodeIfPresent([PlateSetAssignment].self, forKey: .plateSetAssignments)
            ?? []
    }
}

/// Abstract movement referenced by training plans, independent of a gym or machine.
public struct Exercise: Codable, Sendable, Equatable, Identifiable, Hashable {
    public let id: UUID
    public var name: String
    public var primaryMuscles: [String]
    public var secondaryMuscles: [String]
    public var description: String
    /// Rest after a set in free workouts and plan entries without their own rest, or nil for the app default.
    public var defaultRestSeconds: Int?

    public init(
        id: UUID = UUID(),
        name: String,
        primaryMuscles: [String] = [],
        secondaryMuscles: [String] = [],
        description: String = "",
        defaultRestSeconds: Int? = nil
    ) {
        self.id = id
        self.name = name
        self.primaryMuscles = primaryMuscles
        self.secondaryMuscles = secondaryMuscles
        self.description = description
        self.defaultRestSeconds = defaultRestSeconds
    }

    /// Only the id and the name are required by `spec/export.schema.json`.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        primaryMuscles = try container.decodeIfPresent([String].self, forKey: .primaryMuscles) ?? []
        secondaryMuscles =
            try container.decodeIfPresent([String].self, forKey: .secondaryMuscles) ?? []
        description = try container.decodeIfPresent(String.self, forKey: .description) ?? ""
        defaultRestSeconds = try container.decodeIfPresent(Int.self, forKey: .defaultRestSeconds)
    }
}

/// Whether a variant applies automatically to every gym or only to explicitly selected gyms.
public enum GymAvailability: String, Codable, Sendable, CaseIterable, Equatable {
    /// Available automatically in every existing and future gym (e.g., free weights, bodyweight).
    case allGyms
    /// Available only in the gyms listed in `gymIds` (empty list = unassigned).
    case selectedGyms
}

/// Concrete equipment execution of an exercise. History and progression belong to the variant.
public struct Variant: Codable, Sendable, Equatable, Identifiable, Hashable {
    public let id: UUID
    public var exerciseId: UUID
    /// What the user calls the device, for example "Leg press 45°", or nil to show the equipment.
    public var name: String?
    public var gymAvailability: GymAvailability
    public var gymIds: [UUID]
    public var equipment: String
    public var weightKind: WeightKind
    public var weightStep: Double?
    public var baseWeight: Double?
    public var availableWeights: [Double]?
    public var settings: String
    public var externalVideoURL: URL?
    /// The user's own setup text, or nil to show the text of the matching standard exercise.
    public var setup: String?
    /// The user's own execution text, or nil to show the text of the matching standard exercise.
    public var execution: String?
    /// Where plates are loaded, or nil without the plate calculator.
    public var plateLoading: PlateLoading?

    public struct MachineLoadBreakdown: Sendable, Equatable {
        public enum Kind: Sendable, Equatable {
            /// Assisted machine setting: `baseWeight + loggedAssistance`.
            case assistedMachineSetting
            /// Plates or stack load to add beyond `baseWeight`: `max(0, loggedTotal - baseWeight)`.
            case additionalPlates
            /// Combined external load including `baseWeight`: `baseWeight + loggedAdded`.
            case totalAddedWithBase
        }

        public var kind: Kind
        public var value: Double
        public var baseWeight: Double

        public init(kind: Kind, value: Double, baseWeight: Double) {
            self.kind = kind
            self.value = value
            self.baseWeight = baseWeight
        }
    }

    public init(
        id: UUID = UUID(),
        exerciseId: UUID,
        gymAvailability: GymAvailability = .selectedGyms,
        gymIds: [UUID] = [],
        equipment: String,
        weightKind: WeightKind = .absolute,
        weightStep: Double? = nil,
        baseWeight: Double? = nil,
        availableWeights: [Double]? = nil,
        settings: String = "",
        externalVideoURL: URL? = nil,
        setup: String? = nil,
        execution: String? = nil,
        plateLoading: PlateLoading? = nil,
        name: String? = nil
    ) {
        self.id = id
        self.exerciseId = exerciseId
        self.gymAvailability = gymAvailability
        self.gymIds = gymIds
        self.equipment = equipment
        self.weightKind = weightKind
        self.weightStep = weightStep
        self.baseWeight = Self.normalizeBaseWeight(baseWeight)
        self.availableWeights = WeightMath.sortedUnique(availableWeights)
        self.settings = settings
        self.externalVideoURL = ReferenceVideoLink.url(from: externalVideoURL)
        self.setup = setup
        self.execution = execution
        self.plateLoading = plateLoading
        self.name = Self.normalizeName(name)
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case exerciseId
        case name
        case gymAvailability
        case gymIds
        case equipment
        case weightKind
        case weightStep
        case baseWeight
        case availableWeights
        case settings
        case externalVideoURL
        case setup
        case execution
        case plateLoading
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        exerciseId = try container.decode(UUID.self, forKey: .exerciseId)
        gymAvailability =
            try container.decodeIfPresent(GymAvailability.self, forKey: .gymAvailability)
            ?? .selectedGyms
        gymIds = try container.decodeIfPresent([UUID].self, forKey: .gymIds) ?? []
        equipment = try container.decode(String.self, forKey: .equipment)
        weightKind = try container.decode(WeightKind.self, forKey: .weightKind)
        weightStep = try container.decodeIfPresent(Double.self, forKey: .weightStep)
        let rawBase = try container.decodeIfPresent(Double.self, forKey: .baseWeight)
        baseWeight = Self.normalizeBaseWeight(rawBase)
        let rawWeights = try container.decodeIfPresent([Double].self, forKey: .availableWeights)
        availableWeights = WeightMath.sortedUnique(rawWeights)
        settings = try container.decodeIfPresent(String.self, forKey: .settings) ?? ""
        // Text that is no web address is dropped, so that it does not stop the whole import.
        let rawVideoLink = try container.decodeIfPresent(String.self, forKey: .externalVideoURL)
        externalVideoURL = rawVideoLink.flatMap(ReferenceVideoLink.url(from:))
        setup = try container.decodeIfPresent(String.self, forKey: .setup)
        execution = try container.decodeIfPresent(String.self, forKey: .execution)
        plateLoading = try container.decodeIfPresent(PlateLoading.self, forKey: .plateLoading)
        name = Self.normalizeName(try container.decodeIfPresent(String.self, forKey: .name))
    }

    /// Computes the derived machine/plate setting from a logged net weight when `baseWeight` is configured.
    public func machineLoadBreakdown(forLoggedWeight loggedWeight: Double?) -> MachineLoadBreakdown?
    {
        guard
            weightKind != .bodyweight,
            let base = Self.normalizeBaseWeight(baseWeight),
            let logged = loggedWeight,
            logged.isFinite
        else {
            return nil
        }
        let magnitude = max(0, logged)
        switch weightKind {
        case .assisted:
            return MachineLoadBreakdown(
                kind: .assistedMachineSetting,
                value: WeightMath.normalized(base + magnitude),
                baseWeight: base
            )
        case .absolute:
            return MachineLoadBreakdown(
                kind: .additionalPlates,
                value: WeightMath.normalized(max(0, magnitude - base)),
                baseWeight: base
            )
        case .added:
            return MachineLoadBreakdown(
                kind: .totalAddedWithBase,
                value: WeightMath.normalized(base + magnitude),
                baseWeight: base
            )
        case .bodyweight:
            return nil
        }
    }

    private static func normalizeName(_ raw: String?) -> String? {
        let name = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? nil : name
    }

    private static func normalizeBaseWeight(_ raw: Double?) -> Double? {
        guard let raw, raw.isFinite, raw > 0 else { return nil }
        return WeightMath.normalized(raw)
    }

    /// Returns whether this variant is available when training in `gymId` (`nil` = no gym selected).
    public func isAvailable(in gymId: UUID?) -> Bool {
        guard let gymId else { return true }
        return gymAvailability == .allGyms || gymIds.contains(gymId)
    }
}

/// Resolves which variants apply to an exercise in a given gym context.
public enum VariantResolver {
    /// Returns all variants of `exerciseId` available in `gymId` (all variants when `gymId == nil`).
    public static func matchingVariants(
        for exerciseId: UUID,
        in gymId: UUID?,
        from variants: [Variant]
    ) -> [Variant] {
        variants.filter { $0.exerciseId == exerciseId && $0.isAvailable(in: gymId) }
    }

    /// Variant to preselect for `exerciseId`: the last one trained on `trainingDayId`, otherwise the last one
    /// trained at all, otherwise a variant assigned to `gymId`, otherwise the first match.
    public static func preferredVariant(
        for exerciseId: UUID,
        in gymId: UUID?,
        trainingDayId: UUID? = nil,
        from variants: [Variant],
        sessions: [WorkoutSession]
    ) -> Variant? {
        let matching = matchingVariants(for: exerciseId, in: gymId, from: variants)
        guard matching.count > 1 else { return matching.first }

        let matchingIds = Set(matching.map(\.id))
        let uses = sessions.compactMap { session in
            session.exercises
                .last { matchingIds.contains($0.variantId) && !$0.sets.isEmpty }
                .map {
                    (variantId: $0.variantId, dayId: session.trainingDayId, date: session.startedAt)
                }
        }
        let sameDayUses = uses.filter { $0.dayId != nil && $0.dayId == trainingDayId }
        if let lastUse = (sameDayUses.isEmpty ? uses : sameDayUses).max(by: { $0.date < $1.date }) {
            return matching.first { $0.id == lastUse.variantId }
        }
        return matching.first { gymId != nil && $0.gymAvailability == .selectedGyms }
            ?? matching.first
    }

    /// Returns variants of `exerciseId` that are *not* yet available in `gymId`, so the UI can offer adoption.
    public static func adoptableVariants(
        for exerciseId: UUID,
        forGym gymId: UUID,
        from variants: [Variant]
    ) -> [Variant] {
        variants.filter { $0.exerciseId == exerciseId && !$0.isAvailable(in: gymId) }
    }
}
