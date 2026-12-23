import Foundation
import SwiftData

/// Adds the user's own setup and execution texts (`3.0.0`). All models of `SchemaV2` are unchanged and reused.
enum SchemaV3: VersionedSchema {
    static let versionIdentifier = Schema.Version(3, 0, 0)

    static var models: [any PersistentModel.Type] {
        SchemaV2.models + [SDVariantInstructions.self]
    }

    /// Exists only for variants with an own text. References its variant by id, because new properties
    /// would change the `SchemaV1` models.
    @Model
    final class SDVariantInstructions {
        var variantId: UUID
        var setup: String?
        var execution: String?

        init(variantId: UUID, setup: String?, execution: String?) {
            self.variantId = variantId
            self.setup = setup
            self.execution = execution
        }
    }
}
