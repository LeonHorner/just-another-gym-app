import Foundation
import SwiftData

/// Adds body weight entries (`7.0.0`). All models of `SchemaV6` are unchanged and reused.
enum SchemaV7: VersionedSchema {
    static let versionIdentifier = Schema.Version(7, 0, 0)

    static var models: [any PersistentModel.Type] {
        SchemaV6.models + [SDBodyWeightEntry.self]
    }

    @Model
    final class SDBodyWeightEntry {
        var id: UUID
        var measuredAt: Date
        /// Body weight in kilograms.
        var weight: Double
        /// Raw `BodyWeightSource`, nil for an entry made in the app.
        var sourceRaw: String?

        init(id: UUID, measuredAt: Date, weight: Double, sourceRaw: String?) {
            self.id = id
            self.measuredAt = measuredAt
            self.weight = weight
            self.sourceRaw = sourceRaw
        }
    }
}
