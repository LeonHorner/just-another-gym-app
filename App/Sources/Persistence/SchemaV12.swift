import Foundation
import SwiftData

/// Adds the main images of variants (`12.0.0`). All models of `SchemaV11` are unchanged and reused.
enum SchemaV12: VersionedSchema {
    static let versionIdentifier = Schema.Version(12, 0, 0)

    static var models: [any PersistentModel.Type] {
        SchemaV11.models + [SDMainImage.self]
    }

    /// Exists only for variants with a main image. References them by id, because a new property would change the
    /// `SchemaV1` models.
    @Model
    final class SDMainImage {
        var variantId: UUID
        /// One of the `localMediaFilenames` of the variant.
        var filename: String
        var zoom: Double
        var centerX: Double
        var centerY: Double

        init(variantId: UUID, filename: String, zoom: Double, centerX: Double, centerY: Double) {
            self.variantId = variantId
            self.filename = filename
            self.zoom = zoom
            self.centerX = centerX
            self.centerY = centerY
        }
    }
}
