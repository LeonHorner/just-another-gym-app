import Foundation

/// Muscle groups offered for an exercise. Stored values stay English and are localized for display only.
enum MuscleCatalog {
    static let all = [
        "Chest", "Back", "Triceps", "Biceps",
        "Front Delts", "Side Delts", "Rear Delts", "Traps", "Forearms",
        "Quads", "Hamstrings", "Glutes", "Adductors", "Lower Back", "Calves", "Abs",
    ]

    /// Keeps imported or formerly typed groups selectable that are not part of the catalog.
    static func including(_ used: [String]) -> [String] {
        used.reduce(into: all) { result, muscle in
            if !result.contains(muscle) {
                result.append(muscle)
            }
        }
    }
}
