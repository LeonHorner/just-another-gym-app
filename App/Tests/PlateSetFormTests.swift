import Foundation
import GymCore
import Testing

@testable import JustAnotherGymApp

@Suite("Plate set form")
@MainActor
struct PlateSetFormTests {
    @Test(
        "A new plate set starts with the usual plates of the unit",
        arguments: [(WeightUnit.kg, "25"), (.lb, "45")]
    )
    func newPlateSet(unit: WeightUnit, heaviest: String) {
        let form = PlateSetForm(plateSet: nil, suggestedName: "Free weights", unit: unit)

        #expect(form.entries.first?.weightText == heaviest)
        #expect(form.plateSet?.name == "Free weights")
        #expect(form.plateSet?.plates == PlateSet.usualPlates(in: unit))
    }

    @Test("Changed plates are stored in kilograms and unchanged ones keep their exact weight")
    func editing() {
        let original = PlateSet(
            name: "Rack",
            plates: [Plate(weight: 20, count: 4), Plate(weight: 5)]
        )
        var form = PlateSetForm(plateSet: original, suggestedName: "", unit: .lb)

        form.entries[0].countText = ""
        form.entries[1].weightText = "10"

        #expect(form.plateSet?.id == original.id)
        #expect(
            form.plateSet?.plates == [
                Plate(weight: 20), Plate(weight: WeightUnit.lb.kilograms(fromValue: 10)),
            ]
        )
    }

    @Test("A plate set needs a name and at least one plate")
    func validation() {
        var form = PlateSetForm(plateSet: nil, suggestedName: " ", unit: .kg)
        #expect(form.plateSet == nil)

        form.name = " Rack "
        #expect(form.plateSet?.name == "Rack")

        form.entries.removeAll()
        #expect(form.plateSet == nil)

        let id = form.addEntry()
        #expect(form.addEntry() == id)
        #expect(form.plateSet == nil)
        form.entries[0].weightText = "20"
        #expect(form.plateSet?.plates == [Plate(weight: 20)])
    }
}

@Suite("Plate texts")
@MainActor
struct PlateTextTests {
    @Test("Repeated plates are counted and the nearest weight names its difference")
    func texts() throws {
        let variant = Variant(
            exerciseId: UUID(),
            equipment: "Barbell",
            baseWeight: 20,
            plateLoading: .perSide
        )
        let set = PlateSet(name: "Rack", plates: [Plate(weight: 20), Plate(weight: 5)])

        let exact = try #require(variant.plateBreakdown(forLoggedWeight: 110, plateSet: set))
        #expect(AppFormatting.formatPlates(exact, unit: .kg).hasPrefix("2 × 20 + 5 kg"))

        let nearest = try #require(variant.plateBreakdown(forLoggedWeight: 112, plateSet: set))
        let text = AppFormatting.formatNearestWeight(nearest, kind: .absolute, unit: .kg)
        #expect(text.contains("110 kg"))
        #expect(text.contains("−2 kg"))
    }
}
