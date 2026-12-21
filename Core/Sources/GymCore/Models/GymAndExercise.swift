import Foundation

/// A physical training location.
public struct Gym: Codable, Sendable, Equatable, Identifiable, Hashable {
    public let id: UUID
    public var name: String

    public init(id: UUID = UUID(), name: String) {
        self.id = id
        self.name = name
    }
}

/// Abstract movement referenced by training plans, independent of a gym or machine.
public struct Exercise: Codable, Sendable, Equatable, Identifiable, Hashable {
    public let id: UUID
    public var name: String
    public var primaryMuscles: [String]
    public var secondaryMuscles: [String]
    public var description: String

    public init(
        id: UUID = UUID(),
        name: String,
        primaryMuscles: [String] = [],
        secondaryMuscles: [String] = [],
        description: String = ""
    ) {
        self.id = id
        self.name = name
        self.primaryMuscles = primaryMuscles
        self.secondaryMuscles = secondaryMuscles
        self.description = description
    }
}

/// Whether a variant applies automatically to every gym or only to explicitly selected gyms.
public enum GymAvailability: String, Codable, Sendable, CaseIterable, Equatable {
    /// Available automatically in every existing and future gym (e.g., free weights, bodyweight).
    case allGyms
    /// Available only in the gyms listed in `gymIds` (empty list = unassigned, e.g., after CSV import).
    case selectedGyms
}

/// Concrete equipment execution of an exercise. History and progression belong to the variant.
public struct Variant: Codable, Sendable, Equatable, Identifiable, Hashable {
    public let id: UUID
    public var exerciseId: UUID
    public var gymAvailability: GymAvailability
    public var gymIds: [UUID]
    public var equipment: String
    public var weightKind: WeightKind
    public var weightStep: Double?
    public var availableWeights: [Double]?
    public var settings: String
    public var externalVideoURL: URL?

    public init(
        id: UUID = UUID(),
        exerciseId: UUID,
        gymAvailability: GymAvailability = .selectedGyms,
        gymIds: [UUID] = [],
        equipment: String,
        weightKind: WeightKind = .absolute,
        weightStep: Double? = nil,
        availableWeights: [Double]? = nil,
        settings: String = "",
        externalVideoURL: URL? = nil
    ) {
        self.id = id
        self.exerciseId = exerciseId
        self.gymAvailability = gymAvailability
        self.gymIds = gymIds
        self.equipment = equipment
        self.weightKind = weightKind
        self.weightStep = weightStep
        self.availableWeights = WeightMath.sortedUnique(availableWeights)
        self.settings = settings
        self.externalVideoURL = externalVideoURL
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case exerciseId
        case gymAvailability
        case gymIds
        case equipment
        case weightKind
        case weightStep
        case availableWeights
        case settings
        case externalVideoURL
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
        let rawWeights = try container.decodeIfPresent([Double].self, forKey: .availableWeights)
        availableWeights = WeightMath.sortedUnique(rawWeights)
        settings = try container.decodeIfPresent(String.self, forKey: .settings) ?? ""
        externalVideoURL = try container.decodeIfPresent(URL.self, forKey: .externalVideoURL)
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

    /// Returns variants of `exerciseId` that are *not* yet available in `gymId`, so the UI can offer adoption.
    public static func adoptableVariants(
        for exerciseId: UUID,
        forGym gymId: UUID,
        from variants: [Variant]
    ) -> [Variant] {
        variants.filter { $0.exerciseId == exerciseId && !$0.isAvailable(in: gymId) }
    }
}
