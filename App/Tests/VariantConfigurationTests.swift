import Foundation
import GymCore
import Testing

@testable import JustAnotherGymApp

@Suite("Variant configuration")
@MainActor
struct VariantConfigurationTests {
    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)

    // MARK: - Weight increment

    @Test("Only the selected increment mode is stored")
    func incrementModesAreExclusive() {
        var form = WeightIncrementForm(weightStep: 5)
        let id = form.addEntry()
        form.entries[0].text = "20"
        #expect(form.entries[0].id == id)

        #expect(form.weightStep == 5)
        #expect(form.availableWeights == nil)

        form.mode = .fixedWeights
        #expect(form.weightStep == nil)
        #expect(form.availableWeights == [20])
    }

    @Test("A variant that has both opens with its fixed weights, which already took precedence")
    func existingVariantWithBoth() {
        let form = WeightIncrementForm(weightStep: 2.5, availableWeights: [20, 25])
        #expect(form.mode == .fixedWeights)
        #expect(form.availableWeights == [20, 25])
        #expect(form.weightStep == nil)
    }

    @Test("Fixed weights can be added and removed, and at least one is needed")
    func editingFixedWeights() {
        var form = WeightIncrementForm(weightStep: nil, availableWeights: [20])
        let added = form.addEntry()
        #expect(form.addEntry() == added, "an empty entry is reused")
        #expect(form.availableWeights == [20], "an empty entry is ignored")

        form.entries[1].text = "22,5"
        #expect(form.availableWeights == [20, 22.5])

        form.removeEntry(id: form.entries[0].id)
        #expect(form.availableWeights == [22.5])
        form.removeEntry(id: added)
        #expect(!form.isValid)
        form.mode = .step
        #expect(form.isValid)
    }

    @Test("A step must be positive", arguments: ["0", "-2", "abc", ""])
    func invalidStep(text: String) {
        var form = WeightIncrementForm()
        form.stepText = text
        #expect(form.weightStep == nil)
    }

    // MARK: - Equipment types

    @Test("Custom types are reusable, without duplicates and presets")
    func customEquipmentTypes() {
        let used = [
            "Barbell", "Landmine", "landmine ", "", "Belt Squat",
            AppFormatting.localizedEquipment("Cable"),
        ]
        #expect(EquipmentCatalog.customTypes(used: used) == ["Belt Squat", "Landmine"])
    }

    @Test("Typed names reuse a preset or an existing custom type")
    func resolvingTypedNames() {
        #expect(EquipmentCatalog.resolve(" barbell ") == "Barbell")
        #expect(EquipmentCatalog.resolve(AppFormatting.localizedEquipment("Machine")) == "Machine")
        #expect(EquipmentCatalog.resolve("Kabelzug") == "Cable")
        #expect(EquipmentCatalog.resolve("LANDMINE", existing: ["Landmine"]) == "Landmine")
        #expect(EquipmentCatalog.resolve("Sled", existing: ["Landmine"]) == "Sled")
    }

    @Test("Additions in parentheses keep the preset recognizable")
    func baseTypeOfCustomTypes() {
        #expect(EquipmentCatalog.baseType("Machine (Hall 2)") == "Machine")
        #expect(
            EquipmentCatalog.baseType(
                "\(AppFormatting.localizedEquipment("Cable")) (Pulley) (Hall 2)"
            ) == "Cable"
        )
        #expect(EquipmentCatalog.baseType("Sled (Hall 2)") == "Sled")
        #expect(EquipmentCatalog.baseType("(Hall 2)") == "(Hall 2)")
    }

    @Test("Machine settings are offered only for equipment with something to adjust")
    func equipmentThatOffersSettings() {
        for equipment in [
            "Machine", "Plate Machine", "Smith Machine", "Cable", "Machine (Hall 2)", "Kabelzug",
            "Leg Press",
        ] {
            #expect(EquipmentCatalog.offersSettings(equipment), "\(equipment)")
        }
        for equipment in [
            "Barbell", "Dumbbell", "Kettlebell", "Pull-Up Bar", "Dip Station", "Dip Belt",
            "Resistance Band", "Bodyweight", "Kurzhantel (weit)",
        ] {
            #expect(!EquipmentCatalog.offersSettings(equipment), "\(equipment)")
        }
    }

    // MARK: - Active variant

    @Test("The Live Activity names the variant of the current exercise")
    func liveActivityShowsVariant() throws {
        let store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { fixedNow }
        )
        let exercise = store.saveExercise(Exercise(name: "Row"))
        let variant = store.saveVariant(
            Variant(exerciseId: exercise.id, gymAvailability: .allGyms, equipment: "Landmine")
        )
        let vm = ActiveWorkoutViewModel.startFreeWorkout(gymId: nil, store: store)
        vm.addExercise(exerciseId: exercise.id, variantId: variant.id, store: store)

        #expect(vm.currentLiveActivitySnapshot(store: store).variantName == "Landmine")
    }

    @Test("Live Activity title joins exercise and variant")
    func liveActivityTitle() {
        var state = RestTimerAttributes.ContentState(
            exerciseName: "Row",
            variantName: "Cable",
            setLabel: "",
            targetSummary: "",
            completedSets: 0,
            totalSets: 1,
            canCheckOff: false,
            phase: .ready,
            endDate: fixedNow,
            totalSeconds: 1
        )
        #expect(state.exerciseTitle == "Row · Cable")
        state.variantName = nil
        #expect(state.exerciseTitle == "Row")
    }
}
