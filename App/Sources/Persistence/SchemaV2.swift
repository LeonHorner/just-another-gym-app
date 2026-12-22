import Foundation
import SwiftData

/// Adds skipped training days (`2.0.0`). All models of `SchemaV1` are unchanged and reused.
enum SchemaV2: VersionedSchema {
    static let versionIdentifier = Schema.Version(2, 0, 0)

    static var models: [any PersistentModel.Type] {
        SchemaV1.models + [SDSkippedTrainingDay.self]
    }

    /// References its plan by id, because a relationship would change the `SchemaV1` models.
    @Model
    final class SDSkippedTrainingDay {
        var id: UUID
        var planId: UUID
        var trainingDayId: UUID
        var skippedAt: Date

        init(id: UUID, planId: UUID, trainingDayId: UUID, skippedAt: Date) {
            self.id = id
            self.planId = planId
            self.trainingDayId = trainingDayId
            self.skippedAt = skippedAt
        }
    }
}
