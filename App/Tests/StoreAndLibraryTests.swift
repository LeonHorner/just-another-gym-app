import Foundation
import GymCore
import Testing

@testable import JustAnotherGymApp

@MainActor
@Suite("Store and library flows")
struct StoreAndLibraryTests {
    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)

    @Test("weight unit and RIR preference default cleanly and persist")
    func settingsPreferences() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let store = GymStore(modelContainer: container, now: { fixedNow })

        #expect(store.weightUnit == .kg)
        #expect(store.showRIRColumn == false)
        #expect(store.isEmptyFirstLaunch == true)

        store.setWeightUnit(.lb)
        store.setShowRIRColumn(true)
        #expect(store.weightUnit == .lb)
        #expect(store.showRIRColumn == true)
    }

    @Test("adding a gym takes only a name and deleting it clears variant references")
    func gymLifecycle() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let store = GymStore(modelContainer: container, now: { fixedNow })

        let gym = try #require(store.addGym(name: "Neighborhood Gym"))
        #expect(store.lastSelectedGymId == gym.id)

        let ex = store.saveExercise(Exercise(name: "Row"))
        let variant = store.saveVariant(
            Variant(exerciseId: ex.id, gymAvailability: .selectedGyms, gymIds: [gym.id], equipment: "Cable")
        )
        #expect(variant.isAvailable(in: gym.id))

        store.deleteGym(id: gym.id)
        #expect(store.lastSelectedGymId == nil)
        let updated = try #require(store.snapshot.variants.first { $0.id == variant.id })
        #expect(updated.gymIds.isEmpty)
    }
}
