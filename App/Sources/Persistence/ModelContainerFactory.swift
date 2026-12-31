import Foundation
import SwiftData

/// Factory for creating the app's versioned SwiftData `ModelContainer` (disk or in-memory).
enum ModelContainerFactory {
    /// The database file of the app, which is used when no other place is given.
    static var defaultStoreURL: URL {
        ModelConfiguration(
            schema: Schema(versionedSchema: SchemaV11.self),
            isStoredInMemoryOnly: false
        ).url
    }

    static func makeContainer(inMemory: Bool = false, storeURL: URL? = nil) throws -> ModelContainer
    {
        let schema = Schema(versionedSchema: SchemaV11.self)
        let configuration: ModelConfiguration
        if inMemory {
            configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        } else if let storeURL {
            configuration = ModelConfiguration(schema: schema, url: storeURL)
        } else {
            configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        }
        return try ModelContainer(
            for: schema,
            migrationPlan: AppMigrationPlan.self,
            configurations: [configuration]
        )
    }
}
