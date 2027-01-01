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
        return variants.contains { matches($0, equipmentType: equipmentType) }
    }

    private func matches(_ variant: Variant, equipmentType: (String) -> String) -> Bool {
        variant.isAvailable(in: gymId)
            && (equipment.isEmpty || equipment.contains(equipmentType(variant.equipment)))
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

    /// Returns the variants that match the text and the filter, sorted by exercise. Every word of the text has to occur
    /// in the name of the exercise, its muscles or the description of the variant, so that "bench dumb" finds the
    /// dumbbell bench press. Variants without a stored exercise are left out.
    ///
    /// - Parameter describe: The displayed name of a variant.
    public static func filterVariants(
        _ variants: [Variant],
        exercises: [Exercise],
        query: String,
        by filter: ExerciseFilter = ExerciseFilter(),
        localizedMuscle: (String) -> String,
        describe: (Variant) -> String,
        equipmentType: (String) -> String = { $0 }
    ) -> [Variant] {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        let exerciseById = Dictionary(
            exercises.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        return
            variants
            .compactMap { variant -> (variant: Variant, name: String)? in
                guard let exercise = exerciseById[variant.exerciseId],
                    filter.matches(exercise, variants: [variant], equipmentType: equipmentType)
                else { return nil }
                let description = describe(variant)
                let isFound = words.allSatisfy { word in
                    contains(description, word)
                        || matches(exercise, term: word, localizedMuscle: localizedMuscle)
                }
                return isFound ? (variant, "\(exercise.name) · \(description)") : nil
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            .map(\.variant)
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
