import Foundation
import Testing

@testable import GymCore

@Suite("Standard exercises")
struct StandardExercisesTests {
    private let catalog: StandardExerciseCatalog

    init() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // Core/Tests/GymCoreTests
            .deletingLastPathComponent()  // Core/Tests
            .deletingLastPathComponent()  // Core
            .deletingLastPathComponent()  // repository root
            .appendingPathComponent("spec/standard-exercises.json")
        catalog = try StandardExerciseCatalog(jsonData: Data(contentsOf: url))
    }

    private func entry(_ name: String) throws -> StandardExerciseCatalog.Entry {
        try #require(catalog.exercises.first { $0.name.en == name })
    }

    private func seeded(_ entries: [StandardExerciseCatalog.Entry], german: Bool = false)
        -> GymDataSnapshot
    {
        GymDataSnapshot(
            exercises: entries.map { $0.exercise(german: german) },
            variants: entries.flatMap { entry in
                entry.variants.map { $0.variant(exerciseId: entry.id) }
            }
        )
    }

    // MARK: - Content

    @Test("ids are unique and names identify exactly one exercise")
    func identityIsUnambiguous() {
        let ids = catalog.exercises.map(\.id) + catalog.exercises.flatMap(\.variants).map(\.id)
        #expect(Set(ids).count == ids.count)

        var owner: [String: UUID] = [:]
        for entry in catalog.exercises {
            for name in entry.allNames {
                let previous = owner.updateValue(entry.id, forKey: name.lowercased())
                #expect(previous == nil || previous == entry.id, "\(name) is used twice")
            }
        }
    }

    @Test(
        "every exercise has a description and every variant a setup and an execution in both languages"
    )
    func textsAreComplete() {
        #expect(!catalog.exercises.isEmpty)
        for entry in catalog.exercises {
            #expect(!entry.variants.isEmpty)
            #expect(!entry.primaryMuscles.isEmpty)
            #expect(Set(entry.variants.map(\.equipment)).count == entry.variants.count)
            let copies =
                [entry.name, entry.description]
                + entry.variants.flatMap { [$0.setup, $0.execution] }
            for copy in copies {
                #expect(!copy.en.isEmpty && !copy.de.isEmpty, "\(entry.name.en) misses a text")
            }
        }
    }

    // MARK: - Adding

    @Test("a new library receives every exercise")
    func emptyLibraryReceivesAll() {
        #expect(catalog.missingEntries(in: GymDataSnapshot()).count == catalog.exercises.count)
    }

    @Test("an exercise that was offered before does not come back")
    func offeredExercisesStayDeleted() throws {
        let bench = try entry("Bench Press")
        let missing = catalog.missingEntries(in: GymDataSnapshot(), offeredIds: [bench.id])
        #expect(!missing.contains { $0.id == bench.id })
        #expect(missing.count == catalog.exercises.count - 1)
    }

    @Test(
        "an own exercise with a known name is not duplicated",
        arguments: [
            "bankdrücken ", "Bankdrücken (Langhantel)", "Bench Press (Paused)", "Brustpresse",
        ]
    )
    func ownExercisesAreNotDuplicated(name: String) throws {
        let bench = try entry("Bench Press")
        let missing = catalog.missingEntries(in: GymDataSnapshot(exercises: [Exercise(name: name)]))
        #expect(!missing.contains { $0.id == bench.id })
        #expect(missing.count == catalog.exercises.count - 1)
    }

    // MARK: - Instructions

    @Test("instructions follow the variant and disappear once its equipment changes")
    func instructionsMatchEquipment() throws {
        let bench = try entry("Bench Press")
        let barbell = try #require(bench.variants.first { $0.equipment == "Barbell" })
        let variant = barbell.variant(exerciseId: bench.id)

        let found = catalog.instructions(
            for: variant,
            exerciseName: "Renamed",
            equipment: "Barbell"
        )
        #expect(found?.setup == barbell.setup)
        #expect(
            catalog.instructions(for: variant, exerciseName: "Renamed", equipment: "Kettlebell")
                == nil
        )
    }

    @Test(
        "own exercises get instructions by name, but assisted and loaded machines are not mixed up"
    )
    func instructionsForOwnExercises() throws {
        let dips = try entry("Dip")
        let assisted = try #require(dips.variants.first { $0.weightKind == .assisted })
        let own = Variant(exerciseId: UUID(), equipment: "Maschine", weightKind: .assisted)
        #expect(
            catalog.instructions(for: own, exerciseName: "Dips", equipment: "Machine")?.setup
                == assisted.setup
        )

        let loaded = Variant(exerciseId: UUID(), equipment: "Maschine", weightKind: .absolute)
        #expect(
            catalog.instructions(for: loaded, exerciseName: "Dips", equipment: "Machine") == nil
        )
        #expect(
            catalog.instructions(for: own, exerciseName: "Something else", equipment: "Machine")
                == nil
        )
    }

    @Test("own texts replace the standard ones one by one")
    func ownInstructions() throws {
        let bench = try entry("Bench Press")
        let barbell = try #require(bench.variants.first { $0.equipment == "Barbell" })
        var variant = barbell.variant(exerciseId: bench.id)
        variant.setup = "Haken 7"

        let shown = catalog.instructions(for: variant, exerciseName: "", equipment: "Barbell")
        #expect(shown?.setup == LocalizedCopy(en: "Haken 7", de: "Haken 7"))
        #expect(shown?.execution == barbell.execution)
        let standard = catalog.standardInstructions(
            for: variant,
            exerciseName: "",
            equipment: "Barbell"
        )
        #expect(standard?.setup == barbell.setup)
    }

    @Test("variants without a standard text can have own instructions")
    func ownInstructionsWithoutStandard() {
        let own = Variant(exerciseId: UUID(), equipment: "Sled", setup: " ", execution: "Push")
        let shown = catalog.instructions(for: own, exerciseName: "Sled Push", equipment: "Sled")
        #expect(shown?.setup.en == "")
        #expect(shown?.execution.en == "Push")
    }

    @Test("an empty or unchanged text is not stored as an own text")
    func ownTextIsNormalized() {
        let standard = LocalizedCopy(en: "Set the seat.", de: "Stell den Sitz ein.")
        #expect(ExerciseInstructions.ownText(" \n", standard: standard) == nil)
        #expect(ExerciseInstructions.ownText("Set the seat.", standard: standard) == nil)
        #expect(ExerciseInstructions.ownText("Stell den Sitz ein.\n", standard: standard) == nil)
        #expect(ExerciseInstructions.ownText(" Seat 4 ", standard: standard) == "Seat 4")
    }

    @Test("own instructions survive a backup and protect the variant from being replaced")
    func ownInstructionsInBackups() throws {
        let bench = try entry("Bench Press")
        let original = seeded([bench], german: true)
        var edited = original
        edited.variants[0].setup = "Haken 7"

        let data = try BackupCodec.export(
            snapshot: edited,
            exportedAt: Date(timeIntervalSince1970: 0)
        )
        #expect(try BackupCodec.decode(data).variants == edited.variants)
        #expect(catalog.importBase(existing: edited, incoming: original) == edited)
    }

    // MARK: - Language

    @Test("untouched standard exercises switch to the other language and back")
    func languageSwitch() {
        for entry in catalog.exercises {
            let german = entry.exercise(german: true)
            let english = entry.exercise(german: false)
            #expect(catalog.localized(german, german: false) == english)
            #expect(catalog.localized(english, german: true) == german)
            #expect(catalog.localized(german, german: true) == german)
        }
    }

    @Test("a language switch keeps the texts the user changed")
    func languageSwitchKeepsOwnTexts() throws {
        let bench = try entry("Bench Press")
        var renamed = bench.exercise(german: true)
        renamed.name = "Meine Bank"
        let switched = catalog.localized(renamed, german: false)
        #expect(switched.name == "Meine Bank")
        #expect(switched.description == bench.description.en)

        var englishName = bench.exercise(german: true)
        englishName.name = bench.name.en
        #expect(catalog.localized(englishName, german: true) == englishName)

        let own = Exercise(name: bench.name.de)
        #expect(catalog.localized(own, german: false) == own)
    }

    @Test("a backup in the other language does not replace untouched standard exercises")
    func backupInOtherLanguage() throws {
        let bench = try entry("Bench Press")
        let existing = seeded([bench], german: false)
        #expect(
            catalog.importBase(existing: existing, incoming: seeded([bench], german: true))
                == existing
        )
    }

    // MARK: - Import

    @Test("a backup replaces untouched standard exercises and variants with its own version")
    func backupReplacesUntouched() throws {
        let bench = try entry("Bench Press")
        let existing = seeded([bench], german: true)
        var incoming = existing
        incoming.exercises[0].name = "Meine Bank"
        incoming.variants[0].settings = "Seat 4"

        let data = try BackupCodec.export(
            snapshot: incoming,
            exportedAt: Date(timeIntervalSince1970: 0)
        )
        let preview = try BackupCodec.previewImport(
            data: data,
            existing: existing,
            standardExercises: catalog
        )

        #expect(preview.addedExercises.map(\.name) == ["Meine Bank"])
        #expect(preview.addedVariants.map(\.settings) == ["Seat 4"])
        #expect(preview.skippedVariantCount == bench.variants.count - 1)
    }

    @Test("a backup never replaces what the user changed or attached media to")
    func backupKeepsChanges() throws {
        let bench = try entry("Bench Press")
        var existing = seeded([bench])
        existing.exercises[0].description = "Own notes"
        existing.variants[0].weightStep = 1
        var incoming = seeded([bench])
        incoming.exercises[0].name = "Other"
        incoming.variants[0].settings = "Seat 4"
        incoming.variants[1].settings = "Seat 5"

        let base = catalog.importBase(
            existing: existing,
            incoming: incoming,
            keepingVariantIds: [existing.variants[1].id]
        )
        #expect(base == existing)
    }

    @Test("an imported own exercise replaces the unused standard exercise with the same name")
    func ownExerciseSupersedesUnused() throws {
        let bench = try entry("Bench Press")
        let squat = try entry("Squat")
        let own = Exercise(name: "Bankdrücken (Langhantel)")
        let incoming = GymDataSnapshot(
            exercises: [own],
            variants: [Variant(exerciseId: own.id, equipment: "Barbell")]
        )

        let base = catalog.importBase(existing: seeded([bench, squat]), incoming: incoming)
        #expect(base.exercises.map(\.id) == [squat.id])
        #expect(base.variants.allSatisfy { $0.exerciseId == squat.id })
    }

    @Test(
        "a standard exercise used in a plan or session stays next to an imported one with the same name"
    )
    func usedStandardExercisesStay() throws {
        let bench = try entry("Bench Press")
        let incoming = GymDataSnapshot(exercises: [Exercise(name: "Bankdrücken")])
        let date = Date(timeIntervalSince1970: 0)

        var planned = seeded([bench])
        let day = TrainingDay(
            name: "Push",
            exercises: [PlanExercise(exerciseId: bench.id, sets: 3, repRange: .hypertrophy)]
        )
        planned.plans = [Plan(name: "Plan", versions: [PlanVersion(createdAt: date, days: [day])])]
        #expect(catalog.importBase(existing: planned, incoming: incoming) == planned)

        var logged = seeded([bench])
        let exercise = SessionExercise(
            variantId: bench.variants[0].id,
            sets: [WorkoutSet(type: .working, weight: 50, reps: 8)]
        )
        logged.sessions = [WorkoutSession(startedAt: date, exercises: [exercise])]
        #expect(catalog.importBase(existing: logged, incoming: incoming) == logged)
    }

    @Test("a standard exercise used in a planned workout stays next to an imported one")
    func standardExercisesInPlannedWorkoutsStay() throws {
        let bench = try entry("Bench Press")
        let incoming = GymDataSnapshot(exercises: [Exercise(name: "Bankdrücken")])
        var existing = seeded([bench])
        existing.plannedWorkouts = [
            PlannedWorkout(
                name: "Hotel",
                exercises: [PlanExercise(exerciseId: bench.id, sets: 3, repRange: .hypertrophy)],
                createdAt: Date(timeIntervalSince1970: 0)
            )
        ]

        #expect(catalog.importBase(existing: existing, incoming: incoming) == existing)
    }
}
