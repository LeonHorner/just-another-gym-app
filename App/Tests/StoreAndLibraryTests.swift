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

    @Test("switching the unit of a gym or the default unit keeps the stored weights")
    func switchingUnitsKeepsWeights() throws {
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { fixedNow }
        )
        let gym = try #require(store.addGym(name: "Hotel Gym"))
        let session = WorkoutSession(
            gymId: gym.id,
            startedAt: fixedNow,
            exercises: [
                SessionExercise(
                    variantId: UUID(),
                    sets: [WorkoutSet(type: .working, weight: 82.5, reps: 8)]
                )
            ]
        )
        store.saveSession(session)

        store.setWeightUnit(.lb, ofGym: gym.id)
        store.setWeightUnit(.lb)
        store.setWeightUnit(.kg)
        store.reload()
        #expect(store.weightUnit(forGym: gym.id) == .lb)
        #expect(store.weightUnit(forGym: nil) == .kg)
        #expect(store.snapshot.sessions == [session])

        store.setWeightUnit(nil, ofGym: gym.id)
        #expect(store.weightUnit(forGym: gym.id) == .kg)
        #expect(store.lastError == nil)
    }

    @Test("imported gyms keep their unit without changing the default unit of a used app")
    func importKeepsGymUnit() throws {
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { fixedNow }
        )
        store.saveSession(WorkoutSession(startedAt: fixedNow))
        let gym = Gym(name: "Hotel Gym")

        store.mergeImportedSnapshot(GymDataSnapshot(weightUnit: .lb, gyms: [gym]))

        #expect(store.weightUnit == .kg)
        #expect(store.weightUnit(forGym: gym.id) == .lb)
    }

    @Test("adding a gym takes only a name and deleting it clears variant references")
    func gymLifecycle() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let store = GymStore(modelContainer: container, now: { fixedNow })

        let gym = try #require(store.addGym(name: "Neighborhood Gym"))
        #expect(store.lastSelectedGymId == gym.id)

        let ex = store.saveExercise(Exercise(name: "Row"))
        let variant = store.saveVariant(
            Variant(
                exerciseId: ex.id,
                gymAvailability: .selectedGyms,
                gymIds: [gym.id],
                equipment: "Cable"
            )
        )
        #expect(variant.isAvailable(in: gym.id))

        store.deleteGym(id: gym.id)
        #expect(store.lastSelectedGymId == nil)
        let updated = try #require(store.snapshot.variants.first { $0.id == variant.id })
        #expect(updated.gymIds.isEmpty)
    }

    @Test("renaming a gym and assigning or unassigning variants preserves variant data")
    func gymRenameAndVariantAssignment() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let store = GymStore(modelContainer: container, now: { fixedNow })

        let gym = try #require(store.addGym(name: "Old Name"))
        store.renameGym(id: gym.id, to: "Perg")
        let renamed = try #require(store.snapshot.gyms.first(where: { $0.id == gym.id }))
        #expect(renamed.name == "Perg")

        let ex = store.saveExercise(Exercise(name: "Chest Press"))
        let variant = store.saveVariant(
            Variant(
                exerciseId: ex.id,
                gymAvailability: .selectedGyms,
                gymIds: [],
                equipment: "Machine"
            )
        )
        #expect(!variant.isAvailable(in: gym.id))

        store.adoptVariant(variant.id, forGym: gym.id)
        let afterAssign = try #require(
            store.snapshot.variants.first(where: { $0.id == variant.id })
        )
        #expect(afterAssign.gymIds == [gym.id])

        store.removeVariant(variant.id, fromGym: gym.id)
        let afterRemove = try #require(
            store.snapshot.variants.first(where: { $0.id == variant.id })
        )
        #expect(afterRemove.gymIds.isEmpty)
        #expect(afterRemove.equipment == "Machine")
    }

    @Test(
        "deletePlan falls back to remaining plan and bulk delete actions clear targeted data cleanly"
    )
    func planSessionAndFullDataDeletion() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let store = GymStore(modelContainer: container, now: { fixedNow })

        let gym = try #require(store.addGym(name: "Main Gym"))
        let ex = store.saveExercise(Exercise(name: "Squat"))
        let variant = store.saveVariant(
            Variant(
                exerciseId: ex.id,
                gymAvailability: .selectedGyms,
                gymIds: [gym.id],
                equipment: "Barbell"
            )
        )
        let v1 = PlanVersion(createdAt: fixedNow, days: [TrainingDay(name: "Day A")])
        let planA = store.createPlan(name: "Plan A", initialVersion: v1)
        let planB = store.createPlan(
            name: "Plan B",
            initialVersion: PlanVersion(createdAt: fixedNow, days: [TrainingDay(name: "Day B")])
        )
        store.setActivePlan(planA.id)

        store.saveSession(
            WorkoutSession(
                startedAt: fixedNow,
                exercises: [
                    SessionExercise(
                        variantId: variant.id,
                        sets: [WorkoutSet(type: .working, weight: 100, reps: 5)]
                    )
                ]
            )
        )

        // Deleting active plan falls back to the remaining plan.
        store.deletePlan(id: planA.id)
        #expect(store.snapshot.plans.count == 1)
        #expect(store.activePlanId == planB.id)
        #expect(store.snapshot.sessions.count == 1)

        // deleteAllSessions keeps plans, exercises, variants, and gyms intact.
        store.deleteAllSessions()
        #expect(store.snapshot.sessions.isEmpty)
        #expect(store.snapshot.plans.count == 1)
        #expect(store.snapshot.exercises.count == 1)
        #expect(store.snapshot.gyms.count == 1)

        // Re-add a session, then deleteAllPlans keeps sessions intact.
        store.saveSession(
            WorkoutSession(
                startedAt: fixedNow,
                exercises: [
                    SessionExercise(
                        variantId: variant.id,
                        sets: [WorkoutSet(type: .working, weight: 102.5, reps: 5)]
                    )
                ]
            )
        )
        store.deleteAllPlans()
        #expect(store.snapshot.plans.isEmpty)
        #expect(store.activePlanId == nil)
        #expect(store.snapshot.sessions.count == 1)

        // deleteAllData wipes everything and increments dataResetCount.
        let beforeResetCount = store.dataResetCount
        store.deleteAllData()
        #expect(store.snapshot.sessions.isEmpty)
        #expect(store.snapshot.plans.isEmpty)
        #expect(store.snapshot.exercises.isEmpty)
        #expect(store.snapshot.variants.isEmpty)
        #expect(store.snapshot.gyms.isEmpty)
        #expect(store.activePlanId == nil)
        #expect(store.lastSelectedGymId == nil)
        #expect(store.dataResetCount == beforeResetCount + 1)
    }
}
