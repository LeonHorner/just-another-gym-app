import Foundation
import GymCore

/// Finds exercises by name or by muscle, in the stored and in the displayed language.
enum ExerciseSearch {
    static func filter(
        _ exercises: [Exercise],
        query: String,
        localizedMuscle: (String) -> String = AppFormatting.localizedMuscle
    ) -> [Exercise] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let sorted = exercises.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
        guard !term.isEmpty else { return sorted }
        // Ignores case and accents, so that "rucken" finds "Rücken".
        return sorted.filter { exercise in
            exercise.name.localizedStandardContains(term)
                || (exercise.primaryMuscles + exercise.secondaryMuscles).contains { muscle in
                    muscle.localizedStandardContains(term)
                        || localizedMuscle(muscle).localizedStandardContains(term)
                }
        }
    }

    /// The name to offer for a new exercise, or nil when the search is empty or names an existing exercise.
    static func newExerciseName(for query: String, in exercises: [Exercise]) -> String? {
        let name = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        let exists = exercises.contains {
            $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame
        }
        return exists ? nil : name
    }
}
