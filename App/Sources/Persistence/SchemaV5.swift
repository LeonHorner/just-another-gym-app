import Foundation
import GymCore
import SwiftData

/// Adds the weight unit of gyms (`5.0.0`). All models of `SchemaV4` are unchanged and reused, but their
/// weights are kilograms from this version on. Before, they were numbers in the selected unit.
enum SchemaV5: VersionedSchema {
    static let versionIdentifier = Schema.Version(5, 0, 0)

    static var models: [any PersistentModel.Type] {
        SchemaV4.models + [SDGymWeightUnit.self]
    }

    /// Exists only for gyms with their own unit. References its gym by id, because a new property would
    /// change the `SchemaV1` models.
    @Model
    final class SDGymWeightUnit {
        var gymId: UUID
        var weightUnitRaw: String

        init(gymId: UUID, weightUnitRaw: String) {
            self.gymId = gymId
            self.weightUnitRaw = weightUnitRaw
        }
    }

    /// Converts the weights of a store that was used in pounds. Stores in kilograms stay untouched.
    static func convertWeightsToKilograms(in context: ModelContext) throws {
        let settings = try context.fetch(FetchDescriptor<SchemaV1.SDAppSettings>()).first
        guard let unit = settings.flatMap({ WeightUnit(rawValue: $0.weightUnitRaw) }), unit != .kg
        else { return }
        for set in try context.fetch(FetchDescriptor<SchemaV1.SDWorkoutSet>()) {
            set.weight = set.weight.map { unit.kilograms(fromValue: $0) }
        }
        for variant in try context.fetch(FetchDescriptor<SchemaV1.SDVariant>()) {
            variant.weightStep = variant.weightStep.map { unit.kilograms(fromStep: $0) }
            variant.baseWeight = variant.baseWeight.map { unit.kilograms(fromValue: $0) }
            variant.availableWeights = variant.availableWeights?.map {
                unit.kilograms(fromValue: $0)
            }
        }
        try context.save()
    }
}
