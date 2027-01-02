import Foundation

/// Text available in both app languages.
public struct LocalizedCopy: Decodable, Sendable, Equatable {
    public let en: String
    public let de: String

    public init(en: String, de: String) {
        self.en = en
        self.de = de
    }

    public func text(german: Bool) -> String {
        german ? de : en
    }
}

/// How to set up and perform one variant. A text the user did not provide is empty.
public struct ExerciseInstructions: Sendable, Equatable {
    public let setup: LocalizedCopy
    public let execution: LocalizedCopy

    public init(setup: LocalizedCopy, execution: LocalizedCopy) {
        self.setup = setup
        self.execution = execution
    }

    /// The own text to store for an edited `text`: nil if it is empty or still the standard text,
    /// so that the variant keeps following the standard text in every language.
    public static func ownText(_ text: String?, standard: LocalizedCopy?) -> String? {
        let trimmed = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != standard?.en, trimmed != standard?.de else { return nil }
        return trimmed
    }

    /// The steps of a setup or execution text: its lines, or its sentences if it is one paragraph.
    /// Markers such as "1." or "-" are left out, because the steps are numbered when shown.
    public static func steps(in text: String) -> [String] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.contains(where: \.isNewline) else { return sentences(in: trimmed) }
        return trimmed.split(whereSeparator: \.isNewline)
            .map { line in
                line.trimmingCharacters(in: .whitespaces)
                    .replacing(#/^(\d+[.)]|[-•*])\s+/#, with: "")
            }
            .filter { !$0.isEmpty }
    }

    /// Splits before a capital letter. A single letter before the period is an abbreviation such as "z. B.".
    private static func sentences(in text: String) -> [String] {
        var sentences: [String] = []
        var current = ""
        for word in text.split(whereSeparator: \.isWhitespace) {
            let previous = current.split(separator: " ").last ?? ""
            let endsSentence =
                previous.last.map { ".!?".contains($0) } == true
                && !(previous.count == 2 && previous.first?.isLetter == true)
            if endsSentence, word.first?.isUppercase == true {
                sentences.append(current)
                current = String(word)
            } else {
                current += current.isEmpty ? word : " \(word)"
            }
        }
        return current.isEmpty ? sentences : sentences + [current]
    }
}

/// Built-in exercises defined by `spec/standard-exercises.json`.
///
/// They become normal user data once added. Their ids are fixed, so backups, updates and both
/// platforms recognize them. Instructions are looked up here and never stored with the user data.
public struct StandardExerciseCatalog: Decodable, Sendable {
    public struct Entry: Decodable, Sendable, Identifiable {
        public let id: UUID
        public let name: LocalizedCopy
        /// Other common names, used to recognize the same exercise in existing data.
        public let aliases: [String]
        public let primaryMuscles: [String]
        public let secondaryMuscles: [String]
        public let description: LocalizedCopy
        public let variants: [VariantEntry]

        public func exercise(german: Bool) -> Exercise {
            Exercise(
                id: id,
                name: name.text(german: german),
                primaryMuscles: primaryMuscles,
                secondaryMuscles: secondaryMuscles,
                description: description.text(german: german)
            )
        }

        var allNames: [String] {
            [name.en, name.de] + aliases
        }
    }

    public struct VariantEntry: Decodable, Sendable, Identifiable {
        public let id: UUID
        public let equipment: String
        public let gymAvailability: GymAvailability
        public let weightKind: WeightKind
        public let weightStep: Double?
        public let setup: LocalizedCopy
        public let execution: LocalizedCopy

        public func variant(exerciseId: UUID) -> Variant {
            Variant(
                id: id,
                exerciseId: exerciseId,
                gymAvailability: gymAvailability,
                equipment: equipment,
                weightKind: weightKind,
                weightStep: weightStep
            )
        }

        var instructions: ExerciseInstructions {
            ExerciseInstructions(setup: setup, execution: execution)
        }
    }

    public let exercises: [Entry]

    public init(exercises: [Entry]) {
        self.exercises = exercises
    }

    public init(jsonData: Data) throws {
        self = try JSONDecoder().decode(Self.self, from: jsonData)
    }

    // MARK: - Adding

    /// Entries to add to `snapshot`: never one that was offered before (the user may have deleted it)
    /// and never one that already exists under its id, name or another common name.
    public func missingEntries(in snapshot: GymDataSnapshot, offeredIds: Set<UUID> = []) -> [Entry]
    {
        let existingIds = Set(snapshot.exercises.map(\.id))
        let existingNames = Set(snapshot.exercises.flatMap { Self.nameKeys($0.name) })
        return exercises.filter { entry in
            !offeredIds.contains(entry.id)
                && !existingIds.contains(entry.id)
                && !entry.allNames.contains { existingNames.contains(Self.nameKey($0)) }
        }
    }

    // MARK: - Language

    /// `exercise` with its standard name and description in the given language. Text the user changed stays.
    ///
    /// Name and description switch together: if one of them is already in the target language, the other
    /// one can only differ because the user entered it.
    public func localized(_ exercise: Exercise, german: Bool) -> Exercise {
        guard let entry = exercises.first(where: { $0.id == exercise.id }) else { return exercise }
        let isInTargetLanguage =
            Self.isWritten(exercise.name, in: entry.name, german: german)
            || Self.isWritten(exercise.description, in: entry.description, german: german)
        guard !isInTargetLanguage else { return exercise }

        var result = exercise
        if exercise.name == entry.name.text(german: !german) {
            result.name = entry.name.text(german: german)
        }
        if exercise.description == entry.description.text(german: !german) {
            result.description = entry.description.text(german: german)
        }
        return result
    }

    /// False for text that is the same in both languages, because it says nothing about the language.
    private static func isWritten(_ text: String, in copy: LocalizedCopy, german: Bool) -> Bool {
        copy.en != copy.de && text == copy.text(german: german)
    }

    // MARK: - Instructions

    /// Instructions to show for `variant`: the user's own texts, completed by the standard ones.
    public func instructions(
        for variant: Variant,
        exerciseName: String,
        equipment: String
    ) -> ExerciseInstructions? {
        let standard = standardInstructions(
            for: variant,
            exerciseName: exerciseName,
            equipment: equipment
        )
        let setup = Self.ownCopy(variant.setup) ?? standard?.setup
        let execution = Self.ownCopy(variant.execution) ?? standard?.execution
        guard setup != nil || execution != nil else { return nil }
        let empty = LocalizedCopy(en: "", de: "")
        return ExerciseInstructions(setup: setup ?? empty, execution: execution ?? empty)
    }

    private static func ownCopy(_ text: String?) -> LocalizedCopy? {
        ExerciseInstructions.ownText(text, standard: nil).map { LocalizedCopy(en: $0, de: $0) }
    }

    /// Standard texts for `variant`, matched by id or, for the user's own exercises, by exercise name.
    /// `equipment` is the canonical English type; instructions for other equipment are never returned.
    public func standardInstructions(
        for variant: Variant,
        exerciseName: String,
        equipment: String
    ) -> ExerciseInstructions? {
        let keys = Self.nameKeys(exerciseName)
        let entry =
            exercises.first { $0.variants.contains { $0.id == variant.id } }
            ?? exercises.first { $0.id == variant.exerciseId }
            ?? exercises.first { entry in
                entry.allNames.contains { keys.contains(Self.nameKey($0)) }
            }
        return entry?.variants.first { candidate in
            candidate.equipment == equipment
                && (candidate.weightKind == .assisted) == (variant.weightKind == .assisted)
        }?.instructions
    }

    // MARK: - Import

    /// The part of `existing` that an import of `incoming` must keep.
    ///
    /// Standard exercises are present on every device before a backup is restored. Untouched ones give
    /// way to the version in the backup, unless only its language differs, and to an own exercise with the
    /// same name. Everything the user changed, uses in a plan, planned workout or session, or lists in
    /// `keepingVariantIds` stays.
    public func importBase(
        existing: GymDataSnapshot,
        incoming: GymDataSnapshot,
        keepingVariantIds: Set<UUID> = []
    ) -> GymDataSnapshot {
        let incomingExercises = Dictionary(
            incoming.exercises.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let incomingVariants = Dictionary(
            incoming.variants.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let supersededIds = supersededExerciseIds(
            existing: existing,
            incoming: incoming,
            keepingVariantIds: keepingVariantIds
        )

        var base = existing
        base.exercises.removeAll { exercise in
            if supersededIds.contains(exercise.id) { return true }
            guard let replacement = incomingExercises[exercise.id] else { return false }
            return localized(replacement, german: false) != localized(exercise, german: false)
                && isUnchanged(exercise)
        }
        base.variants.removeAll { variant in
            if supersededIds.contains(variant.exerciseId) { return true }
            guard let replacement = incomingVariants[variant.id] else { return false }
            return replacement != variant && isUnchanged(variant)
                && !keepingVariantIds.contains(variant.id)
        }
        return base
    }

    private func supersededExerciseIds(
        existing: GymDataSnapshot,
        incoming: GymDataSnapshot,
        keepingVariantIds: Set<UUID>
    ) -> Set<UUID> {
        let incomingIds = Set(incoming.exercises.map(\.id))
        let incomingNames = Set(incoming.exercises.flatMap { Self.nameKeys($0.name) })
        let plans = existing.plans + incoming.plans
        let plannedIds = Set(
            plans.flatMap(\.versions).flatMap(\.days).flatMap(\.exercises).map(\.exerciseId)
                + (existing.plannedWorkouts + incoming.plannedWorkouts).flatMap(\.exercises)
                .map(\.exerciseId)
        )
        let loggedIds = Set(
            (existing.sessions + incoming.sessions).flatMap(\.exercises).map(\.variantId)
        )
        let variantsByExercise = Dictionary(grouping: existing.variants, by: \.exerciseId)

        let superseded = exercises.filter { entry in
            guard
                let exercise = existing.exercises.first(where: { $0.id == entry.id }),
                isUnchanged(exercise),
                !incomingIds.contains(entry.id),
                !plannedIds.contains(entry.id),
                entry.allNames.contains(where: { incomingNames.contains(Self.nameKey($0)) })
            else { return false }
            return (variantsByExercise[entry.id] ?? []).allSatisfy {
                isUnchanged($0) && !loggedIds.contains($0.id) && !keepingVariantIds.contains($0.id)
            }
        }
        return Set(superseded.map(\.id))
    }

    private func isUnchanged(_ exercise: Exercise) -> Bool {
        guard let entry = exercises.first(where: { $0.id == exercise.id }) else { return false }
        return exercise == entry.exercise(german: false) || exercise == entry.exercise(german: true)
    }

    private func isUnchanged(_ variant: Variant) -> Bool {
        guard
            let entry = exercises.first(where: { $0.id == variant.exerciseId }),
            let original = entry.variants.first(where: { $0.id == variant.id })
        else { return false }
        return variant == original.variant(exerciseId: entry.id)
    }

    // MARK: - Names

    private static func nameKey(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// The full name and the name without a trailing addition such as "(Barbell)".
    private static func nameKeys(_ name: String) -> [String] {
        let key = nameKey(name)
        guard key.hasSuffix(")"), let open = key.lastIndex(of: "(") else { return [key] }
        let base = nameKey(String(key[..<open]))
        return base.isEmpty ? [key] : [key, base]
    }
}
