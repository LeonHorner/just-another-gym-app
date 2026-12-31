import Foundation
import SwiftData

/// Adds the default rest of exercises (`11.0.0`). All models of `SchemaV10` are unchanged and reused.
enum SchemaV11: VersionedSchema {
    static let versionIdentifier = Schema.Version(11, 0, 0)

    static var models: [any PersistentModel.Type] {
        SchemaV10.models + [SDExerciseRest.self]
    }

    /// Exists only for exercises with a default rest. References them by id, because a new property would change the
    /// `SchemaV1` models.
    @Model
    final class SDExerciseRest {
        var exerciseId: UUID
        var seconds: Int

        init(exerciseId: UUID, seconds: Int) {
            self.exerciseId = exerciseId
            self.seconds = seconds
        }
    }
}
