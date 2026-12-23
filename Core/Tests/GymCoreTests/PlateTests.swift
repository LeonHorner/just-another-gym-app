import Foundation
import Testing

@testable import GymCore

private struct PlateCaseFile: Decodable {
    let cases: [PlateCase]
}

struct PlateCase: Decodable, Sendable, CustomTestStringConvertible {
    struct VariantSpec: Decodable, Sendable {
        let weightKind: WeightKind
        let plateLoading: PlateLoading
        let baseWeight: Double?
    }

    struct Stack: Decodable, Sendable, Equatable {
        let weight: Double
        let count: Int
    }

    struct Expected: Decodable, Sendable {
        let plates: [Stack]
        let achievableWeight: Double
        let isExact: Bool
    }

    let id: String
    let unit: WeightUnit
    let variant: VariantSpec
    let plates: [Plate]
    let weight: Double
    let expected: Expected

    var testDescription: String { id }

    static let all: [PlateCase] = {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("spec/plates/cases.json")
        return try! JSONDecoder().decode(PlateCaseFile.self, from: Data(contentsOf: url)).cases
    }()
}

@Suite("Plate calculator")
struct PlateCalculatorTests {
    @Test("loads the plates of spec/plates/cases.json", arguments: PlateCase.all)
    func matchesSpec(_ plateCase: PlateCase) throws {
        let unit = plateCase.unit
        let variant = Variant(
            exerciseId: UUID(),
            equipment: "Barbell",
            weightKind: plateCase.variant.weightKind,
            baseWeight: plateCase.variant.baseWeight.map(unit.kilograms(fromValue:)),
            plateLoading: plateCase.variant.plateLoading
        )
        let set = PlateSet(
            name: "Rack",
            plates: plateCase.plates.map {
                Plate(weight: unit.kilograms(fromValue: $0.weight), count: $0.count)
            }
        )

        let result = variant.plateBreakdown(
            forLoggedWeight: unit.kilograms(fromValue: plateCase.weight),
            plateSet: set
        )

        let breakdown = try #require(result)
        let plates = breakdown.plates.map {
            PlateCase.Stack(weight: unit.value(fromKilograms: $0.weight), count: $0.count)
        }
        #expect(plates == plateCase.expected.plates)
        #expect(
            unit.value(fromKilograms: breakdown.achievableWeight)
                == plateCase.expected.achievableWeight
        )
        #expect(breakdown.isExact == plateCase.expected.isExact)
    }

    @Test("a weight in kilograms loaded with plates in pounds names the difference")
    func mixedUnits() throws {
        let variant = Variant(
            exerciseId: UUID(),
            equipment: "Barbell",
            baseWeight: 20,
            plateLoading: .perSide
        )
        let set = PlateSet(
            name: "Rack",
            plates: PlateSet.usualPlates(in: .lb) + [Plate(weight: 1, count: 4)]
        )

        let breakdown = try #require(variant.plateBreakdown(forLoggedWeight: 62.7, plateSet: set))

        // 45 lb and 1 kg on each side of a 20 kg bar.
        #expect(breakdown.plates.map(\.count) == [1, 1])
        #expect(WeightMath.areEqual(breakdown.achievableWeight, 20 + 2 * 21.41165665))
        #expect(!breakdown.isExact)
    }

    @Test(
        "calculates nothing without the option, a weight or loadable plates",
        arguments: [
            (WeightKind.absolute, PlateLoading?.none, Double?.some(60)),
            (.assisted, .perSide, 60),
            (.bodyweight, .total, 60),
            (.absolute, .perSide, nil),
            (.absolute, .perSide, .infinity),
        ]
    )
    func calculatesNothing(kind: WeightKind, loading: PlateLoading?, weight: Double?) {
        let variant = Variant(
            exerciseId: UUID(),
            equipment: "Machine",
            weightKind: kind,
            plateLoading: loading
        )
        let set = PlateSet(name: "Rack", plates: PlateSet.usualPlates(in: .kg))

        #expect(variant.plateBreakdown(forLoggedWeight: weight, plateSet: set) == nil)
    }

    @Test("a mistyped weight and odd plates are still calculated quickly")
    func hugeWeight() throws {
        let variant = Variant(exerciseId: UUID(), equipment: "Barbell", plateLoading: .total)
        let set = PlateSet(name: "Rack", plates: [Plate(weight: 20.001), Plate(weight: 0.013)])

        let breakdown = try #require(
            variant.plateBreakdown(forLoggedWeight: 1_000_000, plateSet: set)
        )

        #expect(abs(breakdown.difference) < 20)
    }
}

@Suite("Plate sets")
struct PlateSetTests {
    private let rack = PlateSet(name: "Rack", plates: [Plate(weight: 20)])
    private let small = PlateSet(name: "Small", plates: [Plate(weight: 5)])

    @Test("keeps usable plates, heaviest first and each weight once")
    func normalizesPlates() {
        let set = PlateSet(
            name: "Rack",
            plates: [
                Plate(weight: 5), Plate(weight: 20, count: 4), Plate(weight: 0),
                Plate(weight: 10, count: 0),
                Plate(weight: 20), Plate(weight: -5),
            ]
        )

        #expect(set.plates == [Plate(weight: 20, count: 4), Plate(weight: 5)])
    }

    @Test("the first plate set becomes the default until another one is marked")
    func defaultPlateSet() {
        var gym = Gym(name: "North")
        #expect(gym.plateSet(forVariant: UUID()) == nil)

        gym.savePlateSet(rack)
        gym.savePlateSet(small)
        #expect(gym.defaultPlateSet == rack)

        gym.defaultPlateSetId = small.id
        #expect(gym.plateSet(forVariant: UUID()) == small)
    }

    @Test("a variant uses its assigned plate set and the default one without an assignment")
    func assignment() {
        let variantId = UUID()
        var gym = Gym(name: "North", plateSets: [rack, small], defaultPlateSetId: rack.id)

        gym.assignPlateSet(small.id, toVariant: variantId)
        #expect(gym.plateSet(forVariant: variantId) == small)
        #expect(gym.plateSet(forVariant: UUID()) == rack)

        gym.assignPlateSet(nil, toVariant: variantId)
        #expect(gym.assignedPlateSet(forVariant: variantId) == nil)
        #expect(gym.plateSet(forVariant: variantId) == rack)
    }

    @Test("removing a plate set also removes its assignments and its default mark")
    func removal() {
        let variantId = UUID()
        var gym = Gym(name: "North", plateSets: [rack, small], defaultPlateSetId: rack.id)
        gym.assignPlateSet(rack.id, toVariant: variantId)

        gym.removePlateSet(id: rack.id)

        #expect(gym.plateSetAssignments.isEmpty)
        #expect(gym.defaultPlateSetId == small.id)
        #expect(gym.plateSet(forVariant: variantId) == small)
    }

    @Test("saving an existing plate set changes it in place")
    func editing() {
        var gym = Gym(name: "North", plateSets: [rack, small], defaultPlateSetId: rack.id)
        let renamed = PlateSet(id: rack.id, name: "Free weights", plates: [Plate(weight: 25)])

        gym.savePlateSet(renamed)

        #expect(gym.plateSets == [renamed, small])
    }

    @Test("a backup keeps plate sets, assignments and the loading of variants")
    func backupRoundTrip() throws {
        let variant = Variant(exerciseId: UUID(), equipment: "Barbell", plateLoading: .perSide)
        var gym = Gym(name: "North", plateSets: [rack, small], defaultPlateSetId: small.id)
        gym.assignPlateSet(rack.id, toVariant: variant.id)
        let snapshot = GymDataSnapshot(weightUnit: .kg, gyms: [gym], variants: [variant])

        let data = try BackupCodec.export(
            snapshot: snapshot,
            exportedAt: Date(timeIntervalSince1970: 0)
        )

        #expect(try BackupCodec.decode(data).snapshot == snapshot)
    }

    @Test("a file with plates in pounds is converted to kilograms")
    func convertsPounds() throws {
        let json = """
            {"formatVersion": 1, "exportedAt": "2026-12-23T12:00:00Z", "weightUnit": "lb", "gyms": [
              {"id": "11111111-1111-1111-1111-111111111111", "name": "North", "plateSets": [
                {"id": "22222222-2222-2222-2222-222222222222", "name": "Rack", "plates": [{"weight": 45, "count": 4}]}
              ]}]}
            """

        let gym = try #require(BackupCodec.decode(Data(json.utf8)).gyms.first)

        #expect(
            gym.defaultPlateSet?.plates == [
                Plate(weight: WeightUnit.lb.kilograms(fromValue: 45), count: 4)
            ]
        )
    }
}
