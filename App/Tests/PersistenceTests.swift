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

    // MARK: - Skipped training days

    @Test("A store created with SchemaV1 opens with its data after the lightweight migration")
    func migratesFromSchemaV1() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "test.store")
        let plan = makePlan()

        do {
            let schema = Schema(versionedSchema: SchemaV1.self)
            let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: url)])
            container.mainContext.insert(GymCoreMapper.makePlanModel(plan))
            try container.mainContext.save()
        }

        let store = GymStore(modelContainer: try ModelContainerFactory.makeContainer(storeURL: url), now: { fixedNow })
        #expect(store.snapshot.plans == [plan])

        store.skipTrainingDay(plan.versions[0].days[0].id, inPlan: plan.id)
        #expect(store.lastError == nil)
        #expect(store.snapshot.plans.first?.skippedDays.count == 1)
    }

    @Test("Skipping advances the cycle without a session and can be undone")
    func skipAndUndo() throws {
        let store = GymStore(modelContainer: try ModelContainerFactory.makeContainer(inMemory: true), now: { fixedNow })
        let plan = makePlan()
        store.mergeImportedSnapshot(GymDataSnapshot(plans: [plan]))
        let days = plan.versions[0].days

        store.skipTrainingDay(days[0].id, inPlan: plan.id)
        let skipped = try #require(store.snapshot.plans.first.flatMap { store.cycleStatus(of: $0) })
        #expect(skipped.nextDay.id == days[1].id)
        #expect(store.snapshot.sessions.isEmpty)

        store.undoSkippedDay(id: try #require(skipped.undoableSkip).id)
        #expect(store.snapshot.plans == [plan])
    }

    @Test("Skipped days are restored from a backup and removed with their plan")
    func skippedDaysFollowTheirPlan() throws {
        let store = GymStore(modelContainer: try ModelContainerFactory.makeContainer(inMemory: true), now: { fixedNow })
        var plan = makePlan()
        plan.skippedDays = [SkippedTrainingDay(trainingDayId: plan.versions[0].days[0].id, skippedAt: fixedNow)]

        store.mergeImportedSnapshot(GymDataSnapshot(plans: [plan]))
        #expect(store.snapshot.plans == [plan])

        store.deletePlan(id: plan.id)
        let skips = try store.modelContainer.mainContext.fetch(FetchDescriptor<SchemaV2.SDSkippedTrainingDay>())
        #expect(skips.isEmpty)
    }

    @Test("An import without existing plans activates the newest plan, later imports keep the active one")
    func importActivatesNewestPlan() throws {
        let store = GymStore(modelContainer: try ModelContainerFactory.makeContainer(inMemory: true), now: { fixedNow })
        let old = Plan(name: "A", versions: [PlanVersion(createdAt: fixedNow.addingTimeInterval(-60))])
        let new = Plan(name: "B", versions: [PlanVersion(createdAt: fixedNow)])
        let later = Plan(name: "C", versions: [PlanVersion(createdAt: fixedNow.addingTimeInterval(60))])

        store.mergeImportedSnapshot(GymDataSnapshot(plans: [old, new]))
        #expect(store.activePlan?.id == new.id)

        store.mergeImportedSnapshot(GymDataSnapshot(plans: [later]))
        #expect(store.activePlan?.id == new.id)
    }

    private func makePlan() -> Plan {
        let version = PlanVersion(createdAt: fixedNow, days: [TrainingDay(name: "Push"), TrainingDay(name: "Pull")])
        return Plan(name: "Push / Pull", versions: [version])
    }
}
