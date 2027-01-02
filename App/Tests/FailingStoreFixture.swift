import Foundation
import GymCore
import SwiftData

@testable import JustAnotherGymApp

/// A store in a temporary folder that can be opened again so that every change fails to be stored.
@MainActor
struct FailingStoreFixture {
    private let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    private var url: URL { folder.appending(path: "test.store") }

    func makeWritableStore() throws -> GymStore {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return GymStore(modelContainer: try ModelContainerFactory.makeContainer(storeURL: url))
    }

    func makeFailingStore() throws -> GymStore {
        let schema = Schema(versionedSchema: SchemaV13.self)
        return GymStore(
            modelContainer: try ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema, url: url, allowsSave: false)]
            )
        )
    }

    func remove() {
        try? FileManager.default.removeItem(at: folder)
    }
}
