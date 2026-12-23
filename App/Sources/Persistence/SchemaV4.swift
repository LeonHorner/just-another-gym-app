import Foundation
import SwiftData

/// Adds the planned duration of plans (`4.0.0`). All models of `SchemaV3` are unchanged and reused.
enum SchemaV4: VersionedSchema {
    static let versionIdentifier = Schema.Version(4, 0, 0)

    static var models: [any PersistentModel.Type] {
        SchemaV3.models + [SDPlanDuration.self]
    }

    /// Exists only for plans with an end. References its plan by id, because a new property would change
    /// the `SchemaV1` models.
    @Model
    final class SDPlanDuration {
        var planId: UUID
        var cycles: Int

        init(planId: UUID, cycles: Int) {
            self.planId = planId
            self.cycles = cycles
        }
    }
}
