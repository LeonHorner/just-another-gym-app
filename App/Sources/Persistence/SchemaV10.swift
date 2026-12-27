import Foundation
import SwiftData

/// Adds inactive gyms (`10.0.0`). All models of `SchemaV9` are unchanged and reused.
enum SchemaV10: VersionedSchema {
    static let versionIdentifier = Schema.Version(10, 0, 0)

    static var models: [any PersistentModel.Type] {
        SchemaV9.models + [SDInactiveGym.self]
    }

    /// Exists only for gyms the user marked as inactive. References them by id, because a new property would change
    /// the `SchemaV1` models.
    @Model
    final class SDInactiveGym {
        var gymId: UUID

        init(gymId: UUID) {
            self.gymId = gymId
        }
    }
}
