import GymCore
import Testing

@testable import JustAnotherGymApp

@MainActor
@Suite("Changes that cannot be stored")
struct FailedChangeTests {
    /// A failing store with one gym.
    private func withFailingStore(_ body: (GymStore) throws -> Void) throws {
        let fixture = FailingStoreFixture()
        defer { fixture.remove() }
        try fixture.makeWritableStore().addGym(name: "North")
        try body(fixture.makeFailingStore())
    }

    @Test("a failed change leaves nothing behind that a later save would store")
    func discardsFailedChange() throws {
        try withFailingStore { store in
            store.addGym(name: "South")

            #expect(store.lastError != nil)
            #expect(store.snapshot.gyms.map(\.name) == ["North"])
            #expect(!store.modelContainer.mainContext.hasChanges)
        }
    }

    @Test("a failed import leaves nothing behind that a later save would store")
    func discardsFailedImport() throws {
        try withFailingStore { store in
            let count = store.importBackup(
                GymDataSnapshot(gyms: [Gym(name: "South")], exercises: [Exercise(name: "Row")]),
                media: nil
            )

            #expect(count == nil)
            #expect(store.snapshot.gyms.map(\.name) == ["North"])
            #expect(!store.modelContainer.mainContext.hasChanges)
        }
    }
}
