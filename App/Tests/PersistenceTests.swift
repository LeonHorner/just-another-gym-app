import Foundation
import GymCore
import SwiftData
import Testing

@testable import JustAnotherGymApp

@MainActor
@Suite("Persistence SchemaV1 and GymCore mapping")
struct PersistenceTests {
    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)

    @Test("round-trips gyms, multi-gym & allGyms variants, versioned plans, free workouts and session supersets")
    func fullSnapshotRoundTrip() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let store = GymStore(modelContainer: container, now: { fixedNow })

        let gymA = Gym(name: "Studio A")
        let gymB = Gym(name: "Studio B")
        let press = Exercise(name: "Chest Press", primaryMuscles: ["Chest"], secondaryMuscles: ["Triceps"])
        let row = Exercise(name: "Cable Row", primaryMuscles: ["Back"])

        let multiGymVariant = Variant(
            exerciseId: press.id,
            gymAvailability: .selectedGyms,
            gymIds: [gymA.id, gymB.id],
            equipment: "Machine",
            weightKind: .absolute,
            weightStep: 2.5,
            settings: "Seat 4"
        )
        let allGymsVariant = Variant(
            exerciseId: row.id,
            gymAvailability: .allGyms,
            equipment: "Cable",
            weightKind: .absolute,
            weightStep: 5.0
        )

        let v1 = PlanVersion(
            createdAt: fixedNow.addingTimeInterval(-7 * 86_400),
            reason: "Initial",
            days: [
                TrainingDay(
                    name: "Day A",
                    exercises: [
                        PlanExercise(exerciseId: press.id, sets: 3, repRange: .hypertrophy, restSeconds: 120),
                        PlanExercise(exerciseId: row.id, sets: 3, repRange: .hypertrophy, restSeconds: 90),
                    ]
                )
            ]
        )
        let plan = Plan(name: "Upper", versions: [v1])

        let freeWorkout = WorkoutSession(
            planVersionId: nil,
            trainingDayId: nil,
            gymId: gymB.id,
            startedAt: fixedNow,
            durationSeconds: 2400,
            exercises: [
                SessionExercise(
                    variantId: multiGymVariant.id,
                    supersetGroup: 1,
                    sets: [
                        WorkoutSet(type: .warmUp, weight: 30, reps: 8),
                        WorkoutSet(type: .working, weight: 50, reps: 10),
                    ]
                ),
                SessionExercise(
                    variantId: allGymsVariant.id,
                    supersetGroup: 1,
                    sets: [WorkoutSet(type: .working, weight: 45, reps: 12)]
                ),
            ]
        )

        store.mergeImportedSnapshot(
            GymDataSnapshot(
                weightUnit: .kg,
                gyms: [gymA, gymB],
                exercises: [press, row],
                variants: [multiGymVariant, allGymsVariant],
                plans: [plan],
                sessions: [freeWorkout]
            )
        )

        let reloaded = store.snapshot
        #expect(reloaded.gyms.count == 2)
        #expect(reloaded.variants.first(where: { $0.id == multiGymVariant.id })?.gymIds == [gymA.id, gymB.id])
        #expect(reloaded.variants.first(where: { $0.id == allGymsVariant.id })?.gymAvailability == .allGyms)
        #expect(reloaded.plans.first?.versions.first?.days.first?.exercises.count == 2)
        #expect(reloaded.sessions.first?.isFreeWorkout == true)
        #expect(reloaded.sessions.first?.exercises.map(\.supersetGroup) == [1, 1])
        #expect(reloaded.sessions.first?.exercises.first?.sets.map(\.type) == [.warmUp, .working])
    }

    @Test("adopting a variant adds gymId without duplicating history")
    func adoptVariantAddsGym() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let store = GymStore(modelContainer: container, now: { fixedNow })

        let gymA = try #require(store.addGym(name: "A"))
        let gymB = try #require(store.addGym(name: "B"))
        let ex = store.saveExercise(Exercise(name: "Row"))
        let variant = store.saveVariant(Variant(exerciseId: ex.id, gymAvailability: .selectedGyms, gymIds: [gymA.id], equipment: "Cable"))

        store.adoptVariant(variant.id, forGym: gymB.id)
        let updated = try #require(store.snapshot.variants.first { $0.id == variant.id })
        #expect(updated.gymIds.contains(gymA.id))
        #expect(updated.gymIds.contains(gymB.id))
    }

    @Test("starter exercise library seeds unique EN/DE entries")
    func starterLibrarySeedsOnce() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let store = GymStore(modelContainer: container, now: { fixedNow })

        let first = store.importStarterExercises(useGerman: true)
        let second = store.importStarterExercises(useGerman: true)
        #expect(first == StarterExerciseLibrary.entries.count)
        #expect(second == 0)
    }

    @Test("assisted variant baseWeight persists cleanly in SwiftData")
    func assistedVariantBaseWeightRoundTrips() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let store = GymStore(modelContainer: container, now: { fixedNow })
        let ex = store.saveExercise(Exercise(name: "Dips", primaryMuscles: ["Chest", "Triceps"]))
        let variant = store.saveVariant(
            Variant(
                exerciseId: ex.id,
                gymAvailability: .allGyms,
                equipment: "Assisted Dip Machine",
                weightKind: .assisted,
                weightStep: 2.5,
                baseWeight: 35
            )
        )

        let reloaded = try #require(store.snapshot.variants.first { $0.id == variant.id })
        #expect(reloaded.baseWeight == 35)
        #expect(
            reloaded.machineLoadBreakdown(forLoggedWeight: 25)
                == Variant.MachineLoadBreakdown(kind: .assistedMachineSetting, value: 60, baseWeight: 35)
        )
    }
}
