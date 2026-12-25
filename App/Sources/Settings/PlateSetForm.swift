import Foundation
import GymCore

/// Form state of a plate set. Numbers are in the unit of the gym.
struct PlateSetForm: Equatable {
    struct Entry: Equatable, Identifiable {
        let id: UUID
        var weightText: String
        /// Number of single plates, empty when there are always enough.
        var countText: String
    }

    var name: String
    var entries: [Entry]
    private let unit: WeightUnit
    private let original: PlateSet?

    /// A new plate set starts with the usual plates, so that only missing ones have to be removed.
    init(plateSet: PlateSet?, suggestedName: String, unit: WeightUnit) {
        name = plateSet?.name ?? suggestedName
        entries = (plateSet?.plates ?? PlateSet.usualPlates(in: unit)).map { plate in
            Entry(
                id: UUID(),
                weightText: AppFormatting.formatWeightNumber(plate.weight, unit: unit),
                countText: plate.count.map(String.init) ?? ""
            )
        }
        self.unit = unit
        original = plateSet
    }

    /// The plate set to store, or nil while the name or every plate is missing.
    var plateSet: PlateSet? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let plates = entries.compactMap { entry in
            AppFormatting.parseDecimalInput(entry.weightText).map {
                Plate(weight: kilograms(fromValue: $0), count: Int(entry.countText))
            }
        }
        let result = PlateSet(id: original?.id ?? UUID(), name: trimmed, plates: plates)
        return trimmed.isEmpty || result.plates.isEmpty ? nil : result
    }

    /// Adds an empty entry and returns its id, or reuses an entry that is still empty.
    mutating func addEntry() -> UUID {
        if let empty = entries.first(where: {
            $0.weightText.trimmingCharacters(in: .whitespaces).isEmpty
        }) {
            return empty.id
        }
        let entry = Entry(id: UUID(), weightText: "", countText: "")
        entries.append(entry)
        return entry.id
    }

    mutating func removeEntry(id: UUID) {
        entries.removeAll { $0.id == id }
    }

    /// Plates whose number was not changed keep their exact weight, also when they are from the other unit.
    private func kilograms(fromValue value: Double) -> Double {
        let unchanged = original?.plates.first {
            WeightMath.areEqual(unit.value(fromKilograms: $0.weight), value)
        }
        return unchanged?.weight ?? unit.kilograms(fromValue: value)
    }
}
