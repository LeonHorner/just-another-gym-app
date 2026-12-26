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
        return sorted.filter { exercise in
            contains(exercise.name, term)
                || (exercise.primaryMuscles + exercise.secondaryMuscles).contains { muscle in
                    contains(muscle, term) || contains(localizedMuscle(muscle), term)
                }
        }
    }

    /// Ignores case, accents and hyphens, so that "rucken" finds "Rücken" and both "sit ups" and
    /// "situps" find "Sit-ups".
    static func contains(_ text: String, _ term: String) -> Bool {
        [" ", ""].contains { replacement in
            let plainTerm = replacingHyphens(in: term, with: replacement)
            let plainText = replacingHyphens(in: text, with: replacement)
            return plainTerm.isEmpty || plainText.localizedStandardContains(plainTerm)
        }
    }

    private static func replacingHyphens(in text: String, with replacement: String) -> String {
        text
            .replacingOccurrences(of: "\\p{Pd}", with: replacement, options: .regularExpression)
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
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
