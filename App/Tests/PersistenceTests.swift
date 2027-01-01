import Foundation
import GymCore
import SwiftData
import Testing

@testable import JustAnotherGymApp

@MainActor
@Suite("Persistence SchemaV1 and GymCore mapping")
struct PersistenceTests {
    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)

    @Test(
        "round-trips gyms, multi-gym & allGyms variants, versioned plans, free workouts and session supersets"
    )
    func fullSnapshotRoundTrip() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let store = GymStore(modelContainer: container, now: { fixedNow })

        let gymA = Gym(name: "Studio A")
        let gymB = Gym(name: "Studio B")
        let press = Exercise(
            name: "Chest Press",
            primaryMuscles: ["Chest"],
            secondaryMuscles: ["Triceps"]
        )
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
                        PlanExercise(
                            exerciseId: press.id,
                            sets: 3,
                            repRange: .hypertrophy,
                            restSeconds: 120
                        ),
                        PlanExercise(
                            exerciseId: row.id,
                            sets: 3,
                            repRange: .hypertrophy,
                            restSeconds: 90
                        ),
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
        #expect(
            reloaded.variants.first(where: { $0.id == multiGymVariant.id })?.gymIds == [
                gymA.id, gymB.id,
            ]
        )
        #expect(
            reloaded.variants.first(where: { $0.id == allGymsVariant.id })?.gymAvailability
                == .allGyms
        )
        #expect(reloaded.plans.first?.versions.first?.days.first?.exercises.count == 2)
        #expect(reloaded.sessions.first?.isFreeWorkout == true)
        #expect(reloaded.sessions.first?.exercises.map(\.supersetGroup) == [1, 1])
        #expect(reloaded.sessions.first?.exercises.first?.sets.map(\.type) == [.warmUp, .working])
    }

    @Test("an import adds the entries with a new id and keeps the existing ones unchanged")
    func importMergesById() throws {
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { fixedNow }
        )
        let gym = try #require(store.addGym(name: "Renamed"))
        let exercise = store.saveExercise(Exercise(name: "Chest Press"))
        let weight = BodyWeightEntry(measuredAt: fixedNow, weight: 70)
        store.saveBodyWeight(weight)
        var oldGym = gym
        oldGym.name = "Old name"
        var oldWeight = weight
        oldWeight.weight = 78
        let newExercise = Exercise(name: "Chest Press")
        let newWeight = BodyWeightEntry(
            measuredAt: fixedNow.addingTimeInterval(-86_400),
            weight: 78.5
        )

        store.mergeImportedSnapshot(
            GymDataSnapshot(
                weightUnit: .lb,
                gyms: [oldGym],
                exercises: [newExercise],
                bodyWeights: [oldWeight, newWeight]
            )
        )

        #expect(store.snapshot.gyms.map(\.name) == ["Renamed"])
        #expect(Set(store.snapshot.exercises.map(\.id)) == [exercise.id, newExercise.id])
        #expect(store.snapshot.bodyWeights == [newWeight, weight])
        #expect(store.weightUnit == .lb)
    }

    @Test("adopting a variant adds gymId without duplicating history")
    func adoptVariantAddsGym() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let store = GymStore(modelContainer: container, now: { fixedNow })

        let gymA = try #require(store.addGym(name: "A"))
        let gymB = try #require(store.addGym(name: "B"))
        let ex = store.saveExercise(Exercise(name: "Row"))
        let variant = store.saveVariant(
            Variant(
                exerciseId: ex.id,
                gymAvailability: .selectedGyms,
                gymIds: [gymA.id],
                equipment: "Cable"
            )
        )

        store.adoptVariant(variant.id, forGym: gymB.id)
        let updated = try #require(store.snapshot.variants.first { $0.id == variant.id })
        #expect(updated.gymIds.contains(gymA.id))
        #expect(updated.gymIds.contains(gymB.id))
    }

    private func makeStoreWithOwnDefaults() throws -> (store: GymStore, defaults: UserDefaults) {
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        return (
            GymStore(modelContainer: container, now: { fixedNow }, userDefaults: defaults), defaults
        )
    }

    @Test("standard exercises are added once, deleted ones stay deleted until all data is deleted")
    func standardExercisesAreAddedOnce() throws {
        let catalog = StandardExerciseCatalog.bundled
        let (store, defaults) = try makeStoreWithOwnDefaults()
        store.saveExercise(Exercise(name: "Bankdrücken"))

        #expect(store.addStandardExercises(useGerman: true) == catalog.exercises.count - 1)
        let squat = try #require(store.snapshot.exercises.first { $0.name == "Kniebeuge" })
        store.deleteExercise(id: squat.id)

        let restarted = GymStore(
            modelContainer: store.modelContainer,
            now: { fixedNow },
            userDefaults: defaults
        )
        #expect(restarted.addStandardExercises(useGerman: true) == 0)
        #expect(!restarted.snapshot.exercises.contains { $0.id == squat.id })

        restarted.deleteAllData()
        #expect(restarted.addStandardExercises(useGerman: false) == catalog.exercises.count)
    }

    @Test("restoring a backup keeps its changes to standard exercises without duplicates")
    func backupRestoresChangedStandardExercises() throws {
        let old = try makeStoreWithOwnDefaults().store
        old.addStandardExercises(useGerman: true)
        var changed = try #require(old.snapshot.variants.first)
        changed.settings = "Sitz 4"
        old.saveVariant(changed)

        let new = try makeStoreWithOwnDefaults().store
        new.addStandardExercises(useGerman: true)
        let preview = try new.previewBackup(old.exportBackupJSON())
        #expect(preview.addedVariants == [changed])
        new.mergeImportedSnapshot(preview.document.snapshot)

        #expect(new.snapshot.exercises.count == old.snapshot.exercises.count)
        #expect(new.snapshot.variants.count == old.snapshot.variants.count)
        #expect(new.snapshot.variants.first { $0.id == changed.id }?.settings == "Sitz 4")
    }

    @Test("changing the machine settings keeps the rest of the variant")
    func savesOnlyMachineSettings() throws {
        let store = try makeStoreWithOwnDefaults().store
        store.addStandardExercises(useGerman: true)
        var expected = try #require(store.snapshot.variants.first)

        store.saveSettings(" Sitz 7 ", ofVariant: expected.id)

        expected.settings = "Sitz 7"
        #expect(store.snapshot.variants.first { $0.id == expected.id } == expected)
    }

    @Test("standard exercises follow the app language unless they were changed")
    func standardExercisesFollowLanguage() throws {
        let store = try makeStoreWithOwnDefaults().store
        store.addStandardExercises(useGerman: true)
        let german = store.snapshot.exercises
        var own = try #require(german.first)
        own.name = "Meine Übung"
        own.description = "Meine Notiz"
        store.saveExercise(own)

        let renamed = store.localizeStandardExercises(useGerman: false)
        let other = try #require(german.last)
        #expect(renamed[other.name] == store.snapshot.exercises.first { $0.id == other.id }?.name)
        #expect(renamed["Meine Übung"] == nil)
        #expect(store.lastError == nil)
        let english = StandardExerciseCatalog.bundled.exercises
            .filter { $0.id != own.id }
            .map { $0.exercise(german: false) }
        #expect(Set(store.snapshot.exercises) == Set(english + [own]))

        store.localizeStandardExercises(useGerman: true)
        #expect(Set(store.snapshot.exercises) == Set(german.dropFirst() + [own]))
    }

    @Test("own exercises with localized equipment get the instructions of the standard exercise")
    func instructionsForOwnExercise() throws {
        let store = try makeStoreWithOwnDefaults().store
        let exercise = store.saveExercise(Exercise(name: "Bankdrücken (Langhantel)"))
        let variant = store.saveVariant(Variant(exerciseId: exercise.id, equipment: "Barbell"))

        #expect(store.instructions(for: variant)?.setup.de.isEmpty == false)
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
                == Variant.MachineLoadBreakdown(
                    kind: .assistedMachineSetting,
                    value: 60,
                    baseWeight: 35
                )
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
            let container = try ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema, url: url)]
            )
            container.mainContext.insert(GymCoreMapper.makePlanModel(plan))
            try container.mainContext.save()
        }

        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(storeURL: url),
            now: { fixedNow }
        )
        #expect(store.snapshot.plans == [plan])

        store.skipTrainingDay(plan.versions[0].days[0].id, inPlan: plan.id)
        #expect(store.lastError == nil)
        #expect(store.snapshot.plans.first?.skippedDays.count == 1)
    }

    @Test(
        "A store created with SchemaV2 keeps its variants and accepts own instructions after the migration"
    )
    func migratesFromSchemaV2() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "test.store")
        let exercise = Exercise(name: "Sled Push")
        var variant = Variant(exerciseId: exercise.id, equipment: "Sled", settings: "Lane 2")
        var plan = makePlan()
        plan.skippedDays = [
            SkippedTrainingDay(trainingDayId: plan.versions[0].days[0].id, skippedAt: fixedNow)
        ]

        do {
            let schema = Schema(versionedSchema: SchemaV2.self)
            let container = try ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema, url: url)]
            )
            container.mainContext.insert(GymCoreMapper.makeExerciseModel(exercise))
            container.mainContext.insert(GymCoreMapper.makeVariantModel(variant))
            container.mainContext.insert(GymCoreMapper.makePlanModel(plan))
            container.mainContext.insert(
                GymCoreMapper.makeSkippedDayModel(plan.skippedDays[0], planId: plan.id)
            )
            try container.mainContext.save()
        }

        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(storeURL: url),
            now: { fixedNow }
        )
        #expect(store.snapshot.exercises == [exercise])
        #expect(store.snapshot.variants == [variant])
        #expect(store.snapshot.plans == [plan])

        variant.execution = "Push with long steps"
        store.saveVariant(variant)
        #expect(store.lastError == nil)
        #expect(store.snapshot.variants == [variant])
    }

    @Test(
        "A store created with SchemaV3 keeps its plans and accepts a duration after the migration"
    )
    func migratesFromSchemaV3() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "test.store")
        let plan = makePlan()

        do {
            let schema = Schema(versionedSchema: SchemaV3.self)
            let container = try ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema, url: url)]
            )
            container.mainContext.insert(GymCoreMapper.makePlanModel(plan))
            try container.mainContext.save()
        }

        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(storeURL: url),
            now: { fixedNow }
        )
        #expect(store.snapshot.plans == [plan])

        store.setPlanDuration(8, ofPlan: plan.id)
        #expect(store.lastError == nil)
        #expect(store.snapshot.plans.first?.durationCycles == 8)
    }

    @Test(
        "A store created with SchemaV4 keeps weights in kilograms and converts weights in pounds",
        arguments: [
            (WeightUnit.kg, 135.0, 5.0, 45.0),
            (.lb, 135 * 0.45359237, 2.5, 45 * 0.45359237),
        ]
    )
    func migratesFromSchemaV4(unit: WeightUnit, weight: Double, step: Double, base: Double) throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "test.store")
        let exercise = Exercise(name: "Bench Press")
        let variant = Variant(
            exerciseId: exercise.id,
            equipment: "Barbell",
            weightStep: 5,
            baseWeight: 45
        )
        let session = WorkoutSession(
            startedAt: fixedNow,
            exercises: [
                SessionExercise(
                    variantId: variant.id,
                    sets: [WorkoutSet(type: .working, weight: 135, reps: 8)]
                )
            ]
        )

        do {
            let schema = Schema(versionedSchema: SchemaV4.self)
            let container = try ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema, url: url)]
            )
            container.mainContext.insert(SchemaV1.SDAppSettings(weightUnitRaw: unit.rawValue))
            container.mainContext.insert(GymCoreMapper.makeExerciseModel(exercise))
            container.mainContext.insert(GymCoreMapper.makeVariantModel(variant))
            container.mainContext.insert(GymCoreMapper.makeSessionModel(session))
            try container.mainContext.save()
        }

        // Opening the migrated store again must not convert a second time.
        for _ in 1...2 {
            let store = GymStore(
                modelContainer: try ModelContainerFactory.makeContainer(storeURL: url),
                now: { fixedNow }
            )
            #expect(store.lastError == nil)
            #expect(store.weightUnit == unit)
            #expect(store.snapshot.sessions.first?.exercises.first?.sets.first?.weight == weight)
            #expect(store.snapshot.variants.first?.weightStep == step)
            #expect(WeightMath.areEqual(store.snapshot.variants.first?.baseWeight ?? 0, base))
        }
    }

    @Test(
        "A store created with SchemaV5 keeps its gyms and variants and accepts plate sets after the migration"
    )
    func migratesFromSchemaV5() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "test.store")
        let gym = Gym(name: "North", weightUnit: .lb)
        let exercise = Exercise(name: "Bench Press")
        let variant = Variant(
            exerciseId: exercise.id,
            equipment: "Barbell",
            weightStep: 2.5,
            baseWeight: 20
        )

        do {
            let schema = Schema(versionedSchema: SchemaV5.self)
            let container = try ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema, url: url)]
            )
            container.mainContext.insert(
                SchemaV1.SDGym(id: gym.id, name: gym.name, createdAt: fixedNow)
            )
            container.mainContext.insert(
                SchemaV5.SDGymWeightUnit(gymId: gym.id, weightUnitRaw: "lb")
            )
            container.mainContext.insert(GymCoreMapper.makeExerciseModel(exercise))
            container.mainContext.insert(GymCoreMapper.makeVariantModel(variant))
            try container.mainContext.save()
        }

        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(storeURL: url),
            now: { fixedNow }
        )
        #expect(store.snapshot.gyms == [gym])
        #expect(store.snapshot.variants == [variant])

        let rack = PlateSet(name: "Rack", plates: [Plate(weight: 20, count: 4), Plate(weight: 5)])
        store.updatePlates(ofGym: gym.id) { $0.savePlateSet(rack) }
        #expect(store.lastError == nil)
        #expect(store.snapshot.gyms.first?.defaultPlateSet == rack)
    }

    @Test(
        "A store created with SchemaV6 keeps its data and accepts body weights after the migration"
    )
    func migratesFromSchemaV6() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "test.store")
        let session = WorkoutSession(startedAt: fixedNow, durationSeconds: 3600)

        do {
            let schema = Schema(versionedSchema: SchemaV6.self)
            let container = try ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema, url: url)]
            )
            container.mainContext.insert(GymCoreMapper.makeSessionModel(session))
            try container.mainContext.save()
        }

        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(storeURL: url),
            now: { fixedNow }
        )
        #expect(store.snapshot.sessions == [session])
        #expect(store.snapshot.bodyWeights.isEmpty)

        let entry = BodyWeightEntry(measuredAt: fixedNow, weight: 78.2)
        store.saveBodyWeight(entry)
        #expect(store.lastError == nil)
        #expect(store.snapshot.bodyWeights == [entry])
    }

    @Test(
        "A store created with SchemaV7 keeps its plans and accepts warm-up sets after the migration"
    )
    func migratesFromSchemaV7() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "test.store")
        let plan = Plan(name: "Push", versions: [makeWarmUpVersion(0, 0)])

        do {
            let schema = Schema(versionedSchema: SchemaV7.self)
            let container = try ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema, url: url)]
            )
            container.mainContext.insert(GymCoreMapper.makePlanModel(plan))
            try container.mainContext.save()
        }

        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(storeURL: url),
            now: { fixedNow }
        )
        #expect(store.snapshot.plans == [plan])

        let version = makeWarmUpVersion(2, 1)
        store.appendPlanVersion(version, toPlan: plan.id)
        #expect(store.lastError == nil)
        #expect(store.snapshot.plans.first?.versions == plan.versions + [version])
    }

    @Test("A store created with SchemaV8 keeps its variants and accepts names after the migration")
    func migratesFromSchemaV8() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "test.store")
        let gymId = UUID()
        let exerciseId = UUID()
        let variantId = UUID()
        let session = WorkoutSession(
            gymId: gymId,
            startedAt: fixedNow,
            exercises: [
                SessionExercise(
                    variantId: variantId,
                    sets: [WorkoutSet(type: .working, weight: 80, reps: 10)]
                )
            ]
        )

        do {
            let schema = Schema(versionedSchema: SchemaV8.self)
            let container = try ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema, url: url)]
            )
            let context = container.mainContext
            context.insert(SchemaV1.SDGym(id: gymId, name: "North", createdAt: fixedNow))
            context.insert(
                SchemaV1.SDExercise(
                    id: exerciseId,
                    name: "Leg Press",
                    primaryMuscles: [],
                    secondaryMuscles: [],
                    exerciseDescription: ""
                )
            )
            context.insert(
                SchemaV1.SDVariant(
                    id: variantId,
                    exerciseId: exerciseId,
                    gymAvailabilityRaw: GymAvailability.selectedGyms.rawValue,
                    gymIds: [gymId],
                    equipment: "Machine",
                    weightKindRaw: WeightKind.absolute.rawValue
                )
            )
            context.insert(GymCoreMapper.makeSessionModel(session))
            try context.save()
        }

        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(storeURL: url),
            now: { fixedNow }
        )
        var variant = try #require(store.snapshot.variants.first)
        #expect(store.snapshot.variants.count == 1)
        #expect(variant.id == variantId)
        #expect(variant.gymIds == [gymId])
        #expect(variant.name == nil)
        #expect(store.snapshot.sessions == [session])

        variant.name = "Technogym"
        store.saveVariant(variant)
        #expect(store.lastError == nil)
        #expect(store.snapshot.variants == [variant])
    }

    @Test("A store created with SchemaV9 keeps its gyms active and lets them be marked as inactive")
    func migratesFromSchemaV9() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "test.store")
        let gym = Gym(name: "North")
        let variantId = UUID()

        do {
            let schema = Schema(versionedSchema: SchemaV9.self)
            let container = try ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema, url: url)]
            )
            let context = container.mainContext
            context.insert(SchemaV1.SDGym(id: gym.id, name: gym.name, createdAt: fixedNow))
            context.insert(
                SchemaV1.SDVariant(
                    id: variantId,
                    exerciseId: UUID(),
                    gymAvailabilityRaw: GymAvailability.selectedGyms.rawValue,
                    gymIds: [gym.id],
                    equipment: "Machine",
                    weightKindRaw: WeightKind.absolute.rawValue
                )
            )
            context.insert(SchemaV9.SDVariantName(variantId: variantId, name: "Technogym"))
            try context.save()
        }

        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(storeURL: url),
            now: { fixedNow }
        )
        #expect(store.snapshot.gyms == [gym])
        #expect(store.snapshot.variants.map(\.name) == ["Technogym"])

        store.setInactive(true, ofGym: gym.id)
        #expect(store.lastError == nil)
        #expect(store.snapshot.gyms.map(\.isInactive) == [true])
    }

    @Test("A store created with SchemaV10 keeps its exercises and lets them have a default rest")
    func migratesFromSchemaV10() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "test.store")
        let gym = Gym(name: "North", isInactive: true)
        var exercise = Exercise(
            name: "Leg Press",
            primaryMuscles: ["Quads"],
            description: "Slow"
        )

        do {
            let schema = Schema(versionedSchema: SchemaV10.self)
            let container = try ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema, url: url)]
            )
            let context = container.mainContext
            context.insert(SchemaV1.SDGym(id: gym.id, name: gym.name, createdAt: fixedNow))
            context.insert(SchemaV10.SDInactiveGym(gymId: gym.id))
            context.insert(GymCoreMapper.makeExerciseModel(exercise))
            try context.save()
        }

        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(storeURL: url),
            now: { fixedNow }
        )
        #expect(store.snapshot.gyms == [gym])
        #expect(store.snapshot.exercises == [exercise])

        exercise.defaultRestSeconds = 150
        store.saveExercise(exercise)
        #expect(store.lastError == nil)
        #expect(store.snapshot.exercises == [exercise])
    }

    @Test(
        "The default rest is changed, cleared, restored from a backup and removed with the exercise"
    )
    func defaultRestFollowsItsExercise() throws {
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { fixedNow }
        )
        let context = store.modelContainer.mainContext
        var exercise = store.saveExercise(Exercise(name: "Leg Press", defaultRestSeconds: 120))
        exercise.defaultRestSeconds = 0
        store.saveExercise(exercise)
        #expect(store.snapshot.exercises == [exercise])

        let backup = try store.previewBackup(store.exportBackupJSON()).document.snapshot
        store.deleteAllData()
        #expect(try context.fetch(FetchDescriptor<SchemaV11.SDExerciseRest>()).isEmpty)
        store.mergeImportedSnapshot(backup)
        #expect(store.snapshot.exercises == [exercise])

        exercise.defaultRestSeconds = nil
        store.saveExercise(exercise)
        #expect(store.snapshot.exercises == [exercise])

        exercise.defaultRestSeconds = 60
        store.saveExercise(exercise)
        store.deleteExercise(id: exercise.id)
        #expect(try context.fetch(FetchDescriptor<SchemaV11.SDExerciseRest>()).isEmpty)
    }

    @Test("A store created with SchemaV11 keeps its photos and lets one become the main image")
    func migratesFromSchemaV11() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "test.store")
        let exercise = Exercise(name: "Leg Press", defaultRestSeconds: 150)
        let variant = Variant(exerciseId: exercise.id, equipment: "Machine")

        do {
            let schema = Schema(versionedSchema: SchemaV11.self)
            let container = try ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema, url: url)]
            )
            let context = container.mainContext
            context.insert(GymCoreMapper.makeExerciseModel(exercise))
            context.insert(SchemaV11.SDExerciseRest(exerciseId: exercise.id, seconds: 150))
            let model = GymCoreMapper.makeVariantModel(variant)
            model.localMediaFilenames = ["a.jpg", "b.jpg"]
            context.insert(model)
            try context.save()
        }

        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(storeURL: url),
            now: { fixedNow }
        )
        #expect(store.snapshot.exercises == [exercise])
        #expect(
            store.localMediaByVariant[variant.id]
                == VariantLocalMedia(localFilenames: ["a.jpg", "b.jpg"])
        )

        let mainImage = MainImage(filename: "b.jpg", crop: ImageCrop(zoom: 2, centerX: 0.25))
        store.saveVariant(
            variant,
            localMediaFilenames: ["a.jpg", "b.jpg"],
            mainImage: mainImage
        )
        #expect(store.lastError == nil)
        #expect(store.localMediaByVariant[variant.id]?.mainImage == mainImage)
    }

    @Test("The main image survives other changes and is removed with its photo or variant")
    func mainImageFollowsItsVariant() throws {
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { fixedNow }
        )
        let context = store.modelContainer.mainContext
        let exercise = store.saveExercise(Exercise(name: "Leg Press"))
        let variant = Variant(exerciseId: exercise.id, equipment: "Machine")
        func chooseMainImage() {
            store.saveVariant(
                variant,
                localMediaFilenames: ["a.jpg", "b.jpg"],
                mainImage: MainImage(filename: "a.jpg")
            )
        }
        func storedCount() throws -> Int {
            try context.fetchCount(FetchDescriptor<SchemaV12.SDMainImage>())
        }

        chooseMainImage()
        store.saveSettings("Seat 4", ofVariant: variant.id)
        #expect(store.localMediaByVariant[variant.id]?.mainImage?.filename == "a.jpg")
        #expect(try storedCount() == 1)

        store.saveVariant(variant, localMediaFilenames: ["b.jpg"])
        #expect(store.localMediaByVariant[variant.id]?.mainImage == nil)
        #expect(try storedCount() == 0)

        chooseMainImage()
        store.deleteVariant(id: variant.id)
        #expect(try storedCount() == 0)

        chooseMainImage()
        store.deleteAllData()
        #expect(try storedCount() == 0)
    }

    @Test(
        "Combined variants keep the main image of the remaining one, or else get another one",
        arguments: [("kept.jpg", "kept.jpg"), (nil, "other.jpg")]
    )
    func mergedMainImage(ofKept filename: String?, expected: String) throws {
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { fixedNow }
        )
        let exercise = store.saveExercise(Exercise(name: "Leg Press"))
        let other = store.saveVariant(
            Variant(exerciseId: exercise.id, equipment: "Machine"),
            localMediaFilenames: ["other.jpg"],
            mainImage: MainImage(filename: "other.jpg")
        )
        let kept = store.saveVariant(
            Variant(exerciseId: exercise.id, equipment: "Machine"),
            localMediaFilenames: ["kept.jpg"],
            mainImage: filename.map { MainImage(filename: $0) }
        )

        #expect(store.mergeVariants([kept.id, other.id], into: kept.id, name: ""))

        #expect(
            store.localMediaByVariant == [
                kept.id: VariantLocalMedia(
                    localFilenames: ["kept.jpg", "other.jpg"],
                    mainImage: MainImage(filename: expected)
                )
            ]
        )
    }

    @Test("An inactive gym is not selected, keeps its data and comes back from a backup")
    func inactiveGym() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let store = GymStore(modelContainer: container, now: { fixedNow })
        let gym = try #require(store.addGym(name: "North"))
        let exercise = store.saveExercise(Exercise(name: "Leg Press"))
        let variant = store.saveVariant(
            Variant(exerciseId: exercise.id, gymIds: [gym.id], equipment: "Machine")
        )
        #expect(store.lastSelectedGymId == gym.id)

        store.setInactive(true, ofGym: gym.id)
        #expect(store.lastSelectedGymId == nil)
        #expect(store.snapshot.activeGyms.isEmpty)
        #expect(store.snapshot.variants == [variant])

        let inactive = store.snapshot.gyms
        let backup = try store.previewBackup(store.exportBackupJSON()).document.snapshot
        store.deleteAllData()
        let context = ModelContext(container)
        #expect(try context.fetch(FetchDescriptor<SchemaV10.SDInactiveGym>()).isEmpty)
        store.mergeImportedSnapshot(backup)
        #expect(store.snapshot.gyms == inactive)

        store.setInactive(false, ofGym: gym.id)
        #expect(store.snapshot.gyms == [gym])

        store.setInactive(true, ofGym: gym.id)
        store.deleteGym(id: gym.id)
        #expect(try context.fetch(FetchDescriptor<SchemaV10.SDInactiveGym>()).isEmpty)
    }

    @Test("The name of a variant is changed, restored from a backup and removed with the variant")
    func nameFollowsItsVariant() throws {
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { fixedNow }
        )
        let context = store.modelContainer.mainContext
        let exercise = store.saveExercise(Exercise(name: "Leg Press"))
        var variant = store.saveVariant(
            Variant(exerciseId: exercise.id, equipment: "Machine", name: "Technogym")
        )
        variant.name = "Matrix"
        store.saveVariant(variant)
        #expect(store.snapshot.variants == [variant])

        let backup = try store.previewBackup(store.exportBackupJSON()).document.snapshot
        store.deleteAllData()
        #expect(try context.fetch(FetchDescriptor<SchemaV9.SDVariantName>()).isEmpty)
        store.mergeImportedSnapshot(backup)
        #expect(store.snapshot.variants == [variant])

        store.deleteVariant(id: variant.id)
        #expect(try context.fetch(FetchDescriptor<SchemaV9.SDVariantName>()).isEmpty)
    }

    @Test(
        "Combined variants leave one with all sets, gyms, media and the plate set, also after a backup"
    )
    func combinesVariants() throws {
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { fixedNow }
        )
        let north = try #require(store.addGym(name: "North"))
        let south = try #require(store.addGym(name: "South"))
        let exercise = store.saveExercise(Exercise(name: "Leg Press"))
        let kept = store.saveVariant(
            Variant(exerciseId: exercise.id, gymIds: [south.id], equipment: "Machine"),
            localMediaFilenames: ["kept.jpg"]
        )
        let duplicate = store.saveVariant(
            Variant(
                exerciseId: exercise.id,
                gymIds: [north.id],
                equipment: "Machine",
                settings: "Seat 4",
                name: "Old"
            ),
            localMediaFilenames: ["duplicate.jpg"]
        )
        let plates = PlateSet(name: "Rack", plates: [Plate(weight: 20)])
        store.updatePlates(ofGym: north.id) {
            $0.savePlateSet(plates)
            $0.assignPlateSet(plates.id, toVariant: duplicate.id)
        }
        let sets = [WorkoutSet(type: .working, weight: 80, reps: 10)]
        // Workouts are sorted by their start, so equal times would leave the compared order open.
        for (day, variant) in [kept, duplicate].enumerated() {
            store.saveSession(
                WorkoutSession(
                    startedAt: fixedNow.addingTimeInterval(Double(day) * 86_400),
                    exercises: [SessionExercise(variantId: variant.id, sets: sets)]
                )
            )
        }

        #expect(store.mergeVariants([kept.id, duplicate.id], into: kept.id, name: " Technogym "))

        let result = try #require(store.snapshot.variants.first)
        #expect(store.snapshot.variants.count == 1)
        #expect(result.id == kept.id)
        #expect(result.name == "Technogym")
        #expect(result.gymIds == [south.id, north.id])
        #expect(result.settings == "Seat 4")
        #expect(
            store.localMediaByVariant[kept.id]?.localFilenames == ["kept.jpg", "duplicate.jpg"]
        )
        #expect(
            store.snapshot.sessions.flatMap(\.exercises)
                == Array(repeating: SessionExercise(variantId: kept.id, sets: sets), count: 2)
        )
        #expect(
            store.snapshot.gyms.first { $0.id == north.id }?.plateSet(forVariant: kept.id) == plates
        )

        let merged = store.snapshot
        let backup = try store.previewBackup(store.exportBackupJSON()).document.snapshot
        store.deleteAllData()
        store.mergeImportedSnapshot(backup)
        #expect(store.snapshot == merged)
    }

    @Test("Variants with different weight types are not combined")
    func rejectsCombiningDifferentVariants() throws {
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { fixedNow }
        )
        let exercise = store.saveExercise(Exercise(name: "Dips"))
        let first = store.saveVariant(Variant(exerciseId: exercise.id, equipment: "Machine"))
        let second = store.saveVariant(
            Variant(exerciseId: exercise.id, equipment: "Machine", weightKind: .assisted)
        )

        #expect(!store.mergeVariants([first.id, second.id], into: first.id, name: ""))
        #expect(store.snapshot.variants.count == 2)
    }

    @Test("Planned warm-up sets belong to their plan version and are removed with the plan")
    func warmUpSetsFollowTheirPlan() throws {
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { fixedNow }
        )
        let versions = [makeWarmUpVersion(1, 0), makeWarmUpVersion(0, 3)]
        let plan = store.createPlan(name: "Push", initialVersion: versions[0])
        store.appendPlanVersion(versions[1], toPlan: plan.id)
        #expect(store.snapshot.plans.first?.versions == versions)

        let backup = try store.previewBackup(store.exportBackupJSON()).document.snapshot
        let context = store.modelContainer.mainContext
        store.deleteAllData()
        #expect(try context.fetch(FetchDescriptor<SchemaV8.SDPlannedWarmUp>()).isEmpty)

        store.mergeImportedSnapshot(backup)
        #expect(store.snapshot.plans.first?.versions == versions)

        store.deletePlan(id: plan.id)
        #expect(try context.fetch(FetchDescriptor<SchemaV8.SDPlannedWarmUp>()).isEmpty)
    }

    @Test("Body weights are replaced by id, sorted by date, restored from a backup and deleted")
    func bodyWeights() throws {
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { fixedNow }
        )
        let older = BodyWeightEntry(
            measuredAt: fixedNow.addingTimeInterval(-86_400),
            weight: 79.6,
            source: .health
        )
        var newer = BodyWeightEntry(measuredAt: fixedNow, weight: 78.2)
        store.saveBodyWeight(newer)
        store.saveBodyWeight(older)
        store.saveBodyWeight(BodyWeightEntry(measuredAt: fixedNow, weight: 5))
        newer.weight = 78.4
        store.saveBodyWeight(newer)
        #expect(store.snapshot.bodyWeights == [older, newer])

        let backup = try store.previewBackup(store.exportBackupJSON()).document.snapshot
        store.deleteAllData()
        #expect(store.snapshot.bodyWeights.isEmpty)
        store.mergeImportedSnapshot(backup)
        #expect(store.snapshot.bodyWeights == [older, newer])

        store.deleteBodyWeight(id: older.id)
        #expect(store.snapshot.bodyWeights == [newer])
    }

    @Test(
        "Plate sets keep order, default and assignments, are restored from a backup and removed with gym and variant"
    )
    func plateSetsFollowGymAndVariant() throws {
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { fixedNow }
        )
        let gym = try #require(store.addGym(name: "North"))
        let exercise = store.saveExercise(Exercise(name: "Leg Press"))
        let variant = store.saveVariant(
            Variant(
                exerciseId: exercise.id,
                equipment: "Plate Machine",
                baseWeight: 40,
                plateLoading: .perSide
            )
        )
        let rack = PlateSet(name: "Rack", plates: [Plate(weight: 20), Plate(weight: 2.5)])
        let heavy = PlateSet(name: "Heavy", plates: [Plate(weight: 50, count: 6)])
        store.updatePlates(ofGym: gym.id) {
            $0.savePlateSet(rack)
            $0.savePlateSet(heavy)
            $0.assignPlateSet(heavy.id, toVariant: variant.id)
        }
        let saved = try #require(store.snapshot.gyms.first)
        #expect(saved.plateSets == [rack, heavy])
        #expect(saved.defaultPlateSetId == rack.id)
        #expect(saved.plateSet(forVariant: variant.id) == heavy)
        #expect(store.snapshot.variants == [variant])

        let backup = try store.previewBackup(store.exportBackupJSON()).document.snapshot
        store.deleteAllData()
        let context = store.modelContainer.mainContext
        #expect(try context.fetch(FetchDescriptor<SchemaV6.SDPlateSet>()).isEmpty)
        store.mergeImportedSnapshot(backup)
        #expect(store.snapshot.gyms == [saved])
        #expect(store.snapshot.variants == [variant])

        store.deleteVariant(id: variant.id)
        #expect(store.snapshot.gyms.first?.plateSetAssignments.isEmpty == true)
        #expect(try context.fetch(FetchDescriptor<SchemaV6.SDVariantPlateLoading>()).isEmpty)
        store.deleteGym(id: gym.id)
        #expect(try context.fetch(FetchDescriptor<SchemaV6.SDPlateSet>()).isEmpty)
    }

    @Test("A duration is kept by new versions, restored from a backup and removed with its plan")
    func durationFollowsItsPlan() throws {
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { fixedNow }
        )
        let version = PlanVersion(createdAt: fixedNow, days: [TrainingDay(name: "Push")])
        let plan = store.createPlan(name: "Split", initialVersion: version, durationCycles: 8)
        store.appendPlanVersion(
            PlanVersion(createdAt: fixedNow.addingTimeInterval(60), days: version.days),
            toPlan: plan.id
        )
        #expect(store.snapshot.plans.first?.durationCycles == 8)

        let backup = try store.previewBackup(store.exportBackupJSON()).document.snapshot
        store.setPlanDuration(nil, ofPlan: plan.id)
        #expect(store.snapshot.plans.first?.durationCycles == nil)

        store.deleteAllData()
        store.mergeImportedSnapshot(backup)
        #expect(store.snapshot.plans.first?.durationCycles == 8)

        store.deletePlan(id: plan.id)
        let context = store.modelContainer.mainContext
        #expect(try context.fetch(FetchDescriptor<SchemaV4.SDPlanDuration>()).isEmpty)
    }

    @Test(
        "Own instructions are saved, reset, restored from a backup and removed with their variant"
    )
    func ownInstructionsFollowTheirVariant() throws {
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { fixedNow }
        )
        let exercise = store.saveExercise(Exercise(name: "Bench Press"))
        var variant = store.saveVariant(
            Variant(exerciseId: exercise.id, equipment: "Barbell", setup: "Hook 7")
        )
        #expect(store.instructions(for: variant)?.setup.en == "Hook 7")

        let backup = try store.previewBackup(store.exportBackupJSON()).document.snapshot
        variant.setup = nil
        store.saveVariant(variant)
        #expect(store.snapshot.variants == [variant])
        #expect(
            store.instructions(for: variant)?.setup
                == store.standardInstructions(for: variant)?.setup
        )

        store.deleteAllData()
        store.mergeImportedSnapshot(backup)
        #expect(store.snapshot.variants.first?.setup == "Hook 7")

        store.deleteExercise(id: exercise.id)
        let context = store.modelContainer.mainContext
        #expect(try context.fetch(FetchDescriptor<SchemaV3.SDVariantInstructions>()).isEmpty)
    }

    @Test("Skipping advances the cycle without a session and can be undone")
    func skipAndUndo() throws {
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { fixedNow }
        )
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
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { fixedNow }
        )
        var plan = makePlan()
        plan.skippedDays = [
            SkippedTrainingDay(trainingDayId: plan.versions[0].days[0].id, skippedAt: fixedNow)
        ]

        store.mergeImportedSnapshot(GymDataSnapshot(plans: [plan]))
        #expect(store.snapshot.plans == [plan])

        store.deletePlan(id: plan.id)
        let skips = try store.modelContainer.mainContext.fetch(
            FetchDescriptor<SchemaV2.SDSkippedTrainingDay>()
        )
        #expect(skips.isEmpty)
    }

    @Test(
        "An import without existing plans activates the newest plan, later imports keep the active one"
    )
    func importActivatesNewestPlan() throws {
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { fixedNow }
        )
        let old = Plan(
            name: "A",
            versions: [PlanVersion(createdAt: fixedNow.addingTimeInterval(-60))]
        )
        let new = Plan(name: "B", versions: [PlanVersion(createdAt: fixedNow)])
        let later = Plan(
            name: "C",
            versions: [PlanVersion(createdAt: fixedNow.addingTimeInterval(60))]
        )

        store.mergeImportedSnapshot(GymDataSnapshot(plans: [old, new]))
        #expect(store.activePlan?.id == new.id)

        store.mergeImportedSnapshot(GymDataSnapshot(plans: [later]))
        #expect(store.activePlan?.id == new.id)
    }

    /// One exercise per number of warm-up sets, each on a day of its own and together on another one.
    private func makeWarmUpVersion(_ first: Int, _ second: Int) -> PlanVersion {
        let exercises = [first, second].map {
            PlanExercise(exerciseId: UUID(), sets: 3, repRange: .hypertrophy, warmUpSets: $0)
        }
        return PlanVersion(
            createdAt: fixedNow.addingTimeInterval(Double(first + second)),
            days: [
                TrainingDay(name: "A", exercises: [exercises[0]]),
                TrainingDay(name: "B", exercises: [exercises[1]]),
                TrainingDay(name: "C", exercises: exercises),
            ]
        )
    }

    private func makePlan() -> Plan {
        let version = PlanVersion(
            createdAt: fixedNow,
            days: [TrainingDay(name: "Push"), TrainingDay(name: "Pull")]
        )
        return Plan(name: "Push / Pull", versions: [version])
    }
}
