import Foundation
import GymCore

/// Muscle groups offered for an exercise. Stored values stay English and are localized for display only.
enum MuscleCatalog {
    static let all = [
        "Chest", "Back", "Triceps", "Biceps",
        "Front Delts", "Side Delts", "Rear Delts", "Traps", "Forearms",
        "Quads", "Hamstrings", "Glutes", "Adductors", "Lower Back", "Calves", "Abs",
    ]

    /// Groups that a plan does not train, in the order of the catalog.
    static func missing(in planned: [PlannedMuscle]) -> [String] {
        let trained = Set(planned.map(\.muscle))
        return all.filter { !trained.contains($0) }
    }

    /// Groups to filter by: only those that `used` contains, in the order of the catalog.
    static func filterOptions(used: [String]) -> [String] {
        including(used).filter(used.contains)
    }

    /// Keeps imported or formerly typed groups selectable that are not part of the catalog.
    static func including(_ used: [String]) -> [String] {
        used.reduce(into: all) { result, muscle in
            if !result.contains(muscle) {
                result.append(muscle)
            }
        }
    }
}
