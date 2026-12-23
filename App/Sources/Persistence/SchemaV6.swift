import Foundation
import SwiftData

/// Adds the plate calculator (`6.0.0`). All models of `SchemaV5` are unchanged and reused.
///
/// The models reference gyms and variants by id, because relationships would change the `SchemaV1` models.
enum SchemaV6: VersionedSchema {
    static let versionIdentifier = Schema.Version(6, 0, 0)

    static var models: [any PersistentModel.Type] {
        SchemaV5.models + [SDPlateSet.self, SDPlateSetAssignment.self, SDVariantPlateLoading.self]
    }

    @Model
    final class SDPlateSet {
        var id: UUID
        var gymId: UUID
        var orderIndex: Int
        var name: String
        var isDefault: Bool
        /// Weight of a single plate in kilograms.
        var plateWeights: [Double]
        /// Number of single plates for each of `plateWeights`, 0 when there are always enough.
        var plateCounts: [Int]

        init(
            id: UUID,
            gymId: UUID,
            orderIndex: Int,
            name: String,
            isDefault: Bool,
            plateWeights: [Double],
            plateCounts: [Int]
        ) {
            self.id = id
            self.gymId = gymId
            self.orderIndex = orderIndex
            self.name = name
            self.isDefault = isDefault
            self.plateWeights = plateWeights
            self.plateCounts = plateCounts
        }
    }

    /// Exists only for variants that use another plate set than the default one of the gym.
    @Model
    final class SDPlateSetAssignment {
        var gymId: UUID
        var variantId: UUID
        var plateSetId: UUID

        init(gymId: UUID, variantId: UUID, plateSetId: UUID) {
            self.gymId = gymId
            self.variantId = variantId
            self.plateSetId = plateSetId
        }
    }

    /// Exists only for variants that use the plate calculator.
    @Model
    final class SDVariantPlateLoading {
        var variantId: UUID
        var plateLoadingRaw: String

        init(variantId: UUID, plateLoadingRaw: String) {
            self.variantId = variantId
            self.plateLoadingRaw = plateLoadingRaw
        }
    }
}
