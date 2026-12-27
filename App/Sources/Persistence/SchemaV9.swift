import Foundation
import SwiftData

/// Adds the names of variants (`9.0.0`). All models of `SchemaV8` are unchanged and reused.
enum SchemaV9: VersionedSchema {
    static let versionIdentifier = Schema.Version(9, 0, 0)

    static var models: [any PersistentModel.Type] {
        SchemaV8.models + [SDVariantName.self]
    }

    /// Exists only for variants with a name. References them by id, because a new property would change the
    /// `SchemaV1` models.
    @Model
    final class SDVariantName {
        var variantId: UUID
        var name: String

        init(variantId: UUID, name: String) {
            self.variantId = variantId
            self.name = name
        }
    }
}
