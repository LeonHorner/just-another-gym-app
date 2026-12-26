import Foundation
import SwiftData

/// Adds the planned warm-up sets of plan exercises (`8.0.0`). All models of `SchemaV7` are unchanged and reused.
enum SchemaV8: VersionedSchema {
    static let versionIdentifier = Schema.Version(8, 0, 0)

    static var models: [any PersistentModel.Type] {
        SchemaV7.models + [SDPlannedWarmUp.self]
    }

    /// Exists only for plan exercises with warm-up sets. References them by id, because a new property would change
    /// the `SchemaV1` models.
    @Model
    final class SDPlannedWarmUp {
        var planId: UUID
        /// Id of the `SDPlanExercise`, not of the exercise itself.
        var planExerciseId: UUID
        var sets: Int

        init(planId: UUID, planExerciseId: UUID, sets: Int) {
            self.planId = planId
            self.planExerciseId = planExerciseId
            self.sets = sets
        }
    }
}
