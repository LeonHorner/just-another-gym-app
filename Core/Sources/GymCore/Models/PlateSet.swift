import Foundation

/// Where the plates of a variant go.
public enum PlateLoading: String, Codable, Sendable, CaseIterable, Equatable {
    /// The same plates on both sides (e.g., barbell, leg press).
    case perSide
    /// All plates in one place (e.g., dip belt, T-bar row).
    case total
}

/// Plates of one weight that can be loaded.
public struct Plate: Codable, Sendable, Equatable, Hashable {
    /// Weight of a single plate in kilograms.
    public var weight: Double
    /// Number of single plates, or nil when there are always enough.
    public var count: Int?

    public init(weight: Double, count: Int? = nil) {
        self.weight = weight
        self.count = count
    }
}

/// Named plates of one area in a gym, for example "Free weights" or "Leg press".
public struct PlateSet: Codable, Sendable, Equatable, Identifiable, Hashable {
    public let id: UUID
    public var name: String
    /// Usable plates, heaviest first, each weight once.
    public private(set) var plates: [Plate]

    public init(id: UUID = UUID(), name: String, plates: [Plate]) {
        self.id = id
        self.name = name
        self.plates = Self.normalized(plates)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(UUID.self, forKey: .id),
            name: try container.decode(String.self, forKey: .name),
            plates: try container.decodeIfPresent([Plate].self, forKey: .plates) ?? []
        )
    }

    /// The usual plates of a gym, to start a new set with.
    public static func usualPlates(in unit: WeightUnit) -> [Plate] {
        let weights = unit == .kg ? [25, 20, 15, 10, 5, 2.5, 1.25] : [45, 35, 25, 10, 5, 2.5]
        return weights.map { Plate(weight: unit.kilograms(fromValue: $0)) }
    }

    private static func normalized(_ plates: [Plate]) -> [Plate] {
        var result: [Plate] = []
        for plate in plates.sorted(by: { $0.weight > $1.weight })
        where plate.weight.isFinite && plate.weight > 0 && (plate.count ?? 1) > 0 {
            if let last = result.last, WeightMath.areEqual(last.weight, plate.weight) { continue }
            result.append(plate)
        }
        return result
    }
}

/// The plate set that a variant uses in a gym instead of the default one.
public struct PlateSetAssignment: Codable, Sendable, Equatable, Hashable {
    public var variantId: UUID
    public var plateSetId: UUID

    public init(variantId: UUID, plateSetId: UUID) {
        self.variantId = variantId
        self.plateSetId = plateSetId
    }
}

extension Gym {
    /// The marked plate set, otherwise the first one.
    public var defaultPlateSet: PlateSet? {
        plateSets.first { $0.id == defaultPlateSetId } ?? plateSets.first
    }

    /// The plate set chosen for the variant in this gym, or nil when it uses the default one.
    public func assignedPlateSet(forVariant variantId: UUID) -> PlateSet? {
        let assignment = plateSetAssignments.first { $0.variantId == variantId }
        return plateSets.first { $0.id == assignment?.plateSetId }
    }

    /// The plate set to use for the variant in this gym.
    public func plateSet(forVariant variantId: UUID) -> PlateSet? {
        assignedPlateSet(forVariant: variantId) ?? defaultPlateSet
    }

    /// Adds the plate set or replaces the one with the same id.
    public mutating func savePlateSet(_ plateSet: PlateSet) {
        if let index = plateSets.firstIndex(where: { $0.id == plateSet.id }) {
            plateSets[index] = plateSet
        } else {
            plateSets.append(plateSet)
        }
        defaultPlateSetId = defaultPlateSet?.id
    }

    /// Variants that used the removed plate set follow the default one again.
    public mutating func removePlateSet(id: UUID) {
        plateSets.removeAll { $0.id == id }
        plateSetAssignments.removeAll { $0.plateSetId == id }
        defaultPlateSetId = defaultPlateSet?.id
    }

    /// Uses the plate set for the variant in this gym, or the default one with nil.
    public mutating func assignPlateSet(_ plateSetId: UUID?, toVariant variantId: UUID) {
        plateSetAssignments.removeAll { $0.variantId == variantId }
        if let plateSetId, plateSets.contains(where: { $0.id == plateSetId }) {
            plateSetAssignments.append(
                PlateSetAssignment(variantId: variantId, plateSetId: plateSetId)
            )
        }
    }
}
