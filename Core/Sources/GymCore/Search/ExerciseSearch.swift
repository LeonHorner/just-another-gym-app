import Foundation

/// Narrows a list of exercises down. Conditions that are not set match every exercise.
public struct ExerciseFilter: Sendable, Equatable {
    /// Primary muscle groups of which an exercise trains at least one. Empty for every muscle.
    public var muscles: Set<String>
    /// Types of equipment of which a variant has to use one. Empty for every equipment.
    public var equipment: Set<String>
    /// Gym in which a variant has to be available.
    public var gymId: UUID?

    public init(muscles: Set<String> = [], equipment: Set<String> = [], gymId: UUID? = nil) {
        self.muscles = muscles
        self.equipment = equipment
        self.gymId = gymId
    }

    /// The filter to start with when looking for a substitute: the same primary muscles.
    public static func substitute(for exercise: Exercise) -> ExerciseFilter {
        ExerciseFilter(muscles: Set(exercise.primaryMuscles))
    }

    public var isActive: Bool {
        self != ExerciseFilter()
    }

    /// Equipment and gym have to apply to the same variant: a machine in another gym does not count.
    func matches(
        _ exercise: Exercise,
        variants: [Variant],
        equipmentType: (String) -> String
    ) -> Bool {
        guard muscles.isEmpty || !muscles.isDisjoint(with: exercise.primaryMuscles) else {
            return false
        }
        guard !equipment.isEmpty || gymId != nil else { return true }
        return variants.contains { variant in
            variant.isAvailable(in: gymId)
                && (equipment.isEmpty || equipment.contains(equipmentType(variant.equipment)))
        }
    }
}

/// Finds exercises by name or by muscle, in the stored and in the displayed language.
public enum ExerciseSearch {
    /// Returns the exercises that match the text and the filter, sorted by name.
    ///
    /// - Parameters:
    ///   - excludedId: The exercise that is being substituted and therefore not offered.
    ///   - localizedMuscle: The displayed name of a stored muscle group.
    ///   - equipmentType: The type behind the stored equipment of a variant, as used in the filter.
    public static func filter(
        _ exercises: [Exercise],
        variants: [Variant] = [],
        query: String,
        by filter: ExerciseFilter = ExerciseFilter(),
        excluding excludedId: UUID? = nil,
        localizedMuscle: (String) -> String,
        equipmentType: (String) -> String = { $0 }
    ) -> [Exercise] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let variantsByExercise = Dictionary(grouping: variants, by: \.exerciseId)
        return
            exercises
            .filter { exercise in
                exercise.id != excludedId
                    && filter.matches(
                        exercise,
                        variants: variantsByExercise[exercise.id] ?? [],
                        equipmentType: equipmentType
                    )
                    && matches(exercise, term: term, localizedMuscle: localizedMuscle)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private static func matches(
        _ exercise: Exercise,
        term: String,
        localizedMuscle: (String) -> String
    ) -> Bool {
        term.isEmpty || contains(exercise.name, term)
            || (exercise.primaryMuscles + exercise.secondaryMuscles).contains { muscle in
                contains(muscle, term) || contains(localizedMuscle(muscle), term)
            }
    }

    /// Ignores case, accents and hyphens, so that "rucken" finds "Rücken" and both "sit ups" and
    /// "situps" find "Sit-ups".
    public static func contains(_ text: String, _ term: String) -> Bool {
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
    public static func newExerciseName(for query: String, in exercises: [Exercise]) -> String? {
        let name = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        let exists = exercises.contains {
            $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame
        }
        return exists ? nil : name
    }
}
