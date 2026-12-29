import Foundation

/// Equipment types offered for a variant: common presets plus every custom type already used by a variant.
enum EquipmentCatalog {
    static let bodyweight = "Bodyweight"

    /// Stored values. They stay English in every app language and are localized for display only.
    static let presets = [
        "Barbell", "Dumbbell", "Kettlebell", "Smith Machine", "Machine", "Plate Machine", "Cable",
        "Pull-Up Bar", "Dip Station", "Dip Belt", "Resistance Band", bodyweight,
    ]

    /// Equipment without anything to adjust, such as a seat, a pad or a pulley.
    private static let withoutSettings: Set = [
        "Barbell", "Dumbbell", "Kettlebell", "Pull-Up Bar", "Dip Station", "Dip Belt",
        "Resistance Band", bodyweight,
    ]

    /// Whether to offer machine settings while there are none yet. Custom types count as machines.
    static func offersSettings(_ raw: String) -> Bool {
        !withoutSettings.contains(baseType(raw))
    }

    /// Custom types from `used` that no preset covers, without duplicates, sorted by name.
    static func customTypes(used: [String]) -> [String] {
        var result: [String] = []
        for candidate in used.map(resolve) where !candidate.isEmpty && !presets.contains(candidate)
        {
            if !result.contains(where: { isSame($0, candidate) }) {
                result.append(candidate)
            }
        }
        return result.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    /// Maps typed or imported text to the preset with the same name, otherwise returns it trimmed.
    static func resolve(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return presets.first { isSame($0, trimmed) || isSame(germanNames[$0] ?? $0, trimmed) }
            ?? trimmed
    }

    /// German names count in every app language, because a backup or an earlier language setting may contain them.
    private static let germanNames = Dictionary(
        uniqueKeysWithValues: presets.map { preset in
            (preset, LocalizedText.string(String.LocalizationValue(preset), languageCode: "de"))
        }
    )

    /// Like `resolve`, but also reuses the spelling of an existing custom type.
    static func resolve(_ raw: String, existing: [String]) -> String {
        let resolved = resolve(raw)
        return existing.first { isSame($0, resolved) } ?? resolved
    }

    /// The preset behind a custom type with additions in parentheses: "Machine (Hall 2)" is a "Machine".
    static func baseType(_ raw: String) -> String {
        let resolved = resolve(raw)
        guard !presets.contains(resolved), resolved.hasSuffix(")"),
            let open = resolved.lastIndex(of: "(")
        else {
            return resolved
        }
        let base = String(resolved[..<open]).trimmingCharacters(in: .whitespacesAndNewlines)
        return base.isEmpty ? resolved : baseType(base)
    }

    /// Types to filter by: only those behind `used`, presets first.
    static func filterOptions(used: [String]) -> [String] {
        let types = used.map(baseType)
        return presets.filter(types.contains) + customTypes(used: types)
    }

    private static func isSame(_ lhs: String, _ rhs: String) -> Bool {
        lhs.localizedCaseInsensitiveCompare(rhs) == .orderedSame
    }
}

/// Form state for how the weight of a variant can change: by a step or between fixed weights, never both.
struct WeightIncrementForm: Equatable {
    enum Mode: Hashable {
        case step
        case fixedWeights
    }

    struct Entry: Equatable, Identifiable {
        let id: UUID
        var text: String
    }

    var mode: Mode
    var stepText: String
    var entries: [Entry]

    /// Takes and returns numbers in the unit of the editor.
    init(weightStep: Double? = 2.5, availableWeights: [Double]? = nil) {
        let weights = availableWeights ?? []
        mode = weights.isEmpty ? .step : .fixedWeights
        stepText = weightStep.map(AppFormatting.formatNumber) ?? ""
        entries = weights.map { Entry(id: UUID(), text: AppFormatting.formatNumber($0)) }
    }

    /// The step to store, or nil while fixed weights are used.
    var weightStep: Double? {
        guard mode == .step, let step = AppFormatting.parseDecimalInput(stepText), step > 0 else {
            return nil
        }
        return step
    }

    /// The weights to store, or nil while a step is used.
    var availableWeights: [Double]? {
        guard mode == .fixedWeights else { return nil }
        let weights = entries.compactMap { AppFormatting.parseDecimalInput($0.text) }.filter {
            $0 >= 0
        }
        return weights.isEmpty ? nil : weights
    }

    /// Fixed weights need at least one entry; without a step the weight is entered freely.
    var isValid: Bool {
        mode == .step || availableWeights != nil
    }

    /// Adds an empty entry and returns its id, or reuses an entry that is still empty.
    mutating func addEntry() -> UUID {
        if let empty = entries.first(where: { $0.text.trimmingCharacters(in: .whitespaces).isEmpty }
        ) {
            return empty.id
        }
        let entry = Entry(id: UUID(), text: "")
        entries.append(entry)
        return entry.id
    }

    mutating func removeEntry(id: UUID) {
        entries.removeAll { $0.id == id }
    }
}
