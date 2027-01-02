import Foundation

/// Errors raised when decoding or validating a versioned JSON backup file.
public enum BackupError: Error, Sendable, Equatable {
    case invalidJSON(String)
    case unsupportedVersion(Int)
    case missingFormatVersion
}

/// Top-level payload defined by `spec/export.schema.json` (`formatVersion: 1`).
public struct BackupDocument: Codable, Sendable, Equatable {
    public var formatVersion: Int
    public var exportedAt: Date
    /// Unit of all weights in the document. Exports use kilograms; `BackupCodec.decode` converts older ones.
    public var weightUnit: WeightUnit
    /// The user's default unit, or nil in older exports, where it is `weightUnit`.
    public var defaultWeightUnit: WeightUnit?
    public var gyms: [Gym]
    public var exercises: [Exercise]
    public var variants: [Variant]
    public var plans: [Plan]
    public var sessions: [WorkoutSession]
    public var bodyWeights: [BodyWeightEntry]
    public var plannedWorkouts: [PlannedWorkout]

    public init(
        formatVersion: Int = ExportFormat.currentVersion,
        exportedAt: Date,
        weightUnit: WeightUnit,
        defaultWeightUnit: WeightUnit? = nil,
        gyms: [Gym] = [],
        exercises: [Exercise] = [],
        variants: [Variant] = [],
        plans: [Plan] = [],
        sessions: [WorkoutSession] = [],
        bodyWeights: [BodyWeightEntry] = [],
        plannedWorkouts: [PlannedWorkout] = []
    ) {
        self.formatVersion = formatVersion
        self.exportedAt = exportedAt
        self.weightUnit = weightUnit
        self.defaultWeightUnit = defaultWeightUnit
        self.gyms = gyms
        self.exercises = exercises
        self.variants = variants
        self.plans = plans
        self.sessions = sessions
        self.bodyWeights = bodyWeights
        self.plannedWorkouts = plannedWorkouts
    }

    private enum CodingKeys: String, CodingKey {
        case formatVersion
        case exportedAt
        case weightUnit
        case defaultWeightUnit
        case gyms
        case exercises
        case variants
        case plans
        case sessions
        case bodyWeights
        case plannedWorkouts
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        formatVersion = try container.decode(Int.self, forKey: .formatVersion)
        exportedAt = try container.decode(Date.self, forKey: .exportedAt)
        weightUnit = try container.decode(WeightUnit.self, forKey: .weightUnit)
        defaultWeightUnit = try container.decodeIfPresent(
            WeightUnit.self,
            forKey: .defaultWeightUnit
        )
        gyms = try container.decodeIfPresent([Gym].self, forKey: .gyms) ?? []
        exercises = try container.decodeIfPresent([Exercise].self, forKey: .exercises) ?? []
        variants = try container.decodeIfPresent([Variant].self, forKey: .variants) ?? []
        plans = try container.decodeIfPresent([Plan].self, forKey: .plans) ?? []
        sessions = try container.decodeIfPresent([WorkoutSession].self, forKey: .sessions) ?? []
        bodyWeights =
            try container.decodeIfPresent([BodyWeightEntry].self, forKey: .bodyWeights) ?? []
        plannedWorkouts =
            try container.decodeIfPresent([PlannedWorkout].self, forKey: .plannedWorkouts) ?? []
    }

    /// Converts this document into a `GymDataSnapshot`.
    public var snapshot: GymDataSnapshot {
        GymDataSnapshot(
            weightUnit: defaultWeightUnit ?? weightUnit,
            gyms: gyms,
            exercises: exercises,
            variants: variants,
            plans: plans,
            sessions: sessions,
            bodyWeights: bodyWeights,
            plannedWorkouts: plannedWorkouts
        )
    }

    /// The same document with the first entry of every id.
    /// See `GymDataSnapshot.keepingFirstEntryOfEachId`.
    func keepingFirstEntryOfEachId() -> BackupDocument {
        var result = self
        result.gyms = gyms.keepingFirstOfEachId()
        result.exercises = exercises.keepingFirstOfEachId()
        result.variants = variants.keepingFirstOfEachId()
        result.plans = plans.keepingFirstOfEachId()
        result.sessions = sessions.keepingFirstOfEachId()
        result.bodyWeights = bodyWeights.keepingFirstOfEachId()
        result.plannedWorkouts = plannedWorkouts.keepingFirstOfEachId()
        return result
    }

    /// The same document with all weights in kilograms.
    func convertedToKilograms() -> BackupDocument {
        guard weightUnit != .kg else { return self }
        let converted = snapshot.convertedToKilograms(from: weightUnit)
        var result = self
        result.weightUnit = .kg
        result.defaultWeightUnit = converted.weightUnit
        result.gyms = converted.gyms
        result.variants = converted.variants
        result.sessions = converted.sessions
        result.bodyWeights = converted.bodyWeights
        return result
    }
}

/// Pure preview describing what importing a backup would add versus skip by UUID.
public struct BackupMergePreview: Sendable, Equatable {
    public var document: BackupDocument
    public var addedGyms: [Gym]
    public var skippedGymCount: Int
    public var addedExercises: [Exercise]
    public var skippedExerciseCount: Int
    public var addedVariants: [Variant]
    public var skippedVariantCount: Int
    public var addedPlans: [Plan]
    public var skippedPlanCount: Int
    public var addedSessions: [WorkoutSession]
    public var skippedSessionCount: Int
    public var addedBodyWeights: [BodyWeightEntry]
    public var skippedBodyWeightCount: Int
    public var addedPlannedWorkouts: [PlannedWorkout]
    public var skippedPlannedWorkoutCount: Int

    public var totalAdditions: Int {
        addedGyms.count + addedExercises.count + addedVariants.count + addedPlans.count
            + addedSessions.count
            + addedBodyWeights.count
            + addedPlannedWorkouts.count
    }

    public var totalSkipped: Int {
        skippedGymCount + skippedExerciseCount + skippedVariantCount + skippedPlanCount
            + skippedSessionCount
            + skippedBodyWeightCount
            + skippedPlannedWorkoutCount
    }
}

/// Encodes, decodes, validates, and previews UUID-based merges for versioned JSON backups.
public enum BackupCodec {
    private struct VersionProbe: Decodable {
        let formatVersion: Int?
    }

    /// Encodes a `GymDataSnapshot` as UTF-8 JSON matching `spec/export.schema.json`.
    public static func export(
        snapshot: GymDataSnapshot,
        exportedAt: Date,
        prettyPrinted: Bool = true
    ) throws -> Data {
        let document = BackupDocument(
            formatVersion: ExportFormat.currentVersion,
            exportedAt: exportedAt,
            weightUnit: .kg,
            defaultWeightUnit: snapshot.weightUnit,
            gyms: snapshot.gyms,
            exercises: snapshot.exercises,
            variants: snapshot.variants,
            plans: snapshot.plans,
            sessions: snapshot.sessions,
            bodyWeights: snapshot.bodyWeights,
            plannedWorkouts: snapshot.plannedWorkouts
        )
        return try encode(document, prettyPrinted: prettyPrinted)
    }

    /// Encodes a `BackupDocument` with UTC ISO 8601 dates.
    public static func encode(_ document: BackupDocument, prettyPrinted: Bool = true) throws -> Data
    {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(formatISO8601UTC(date))
        }
        if prettyPrinted {
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        }
        return try encoder.encode(document)
    }

    /// Decodes and validates a backup payload with all weights in kilograms.
    /// Unknown properties are ignored by design, and an id that occurs more than once keeps its
    /// first entry.
    public static func decode(_ data: Data) throws -> BackupDocument {
        let probe: VersionProbe
        do {
            probe = try JSONDecoder().decode(VersionProbe.self, from: data)
        } catch {
            throw BackupError.invalidJSON(error.localizedDescription)
        }

        guard let version = probe.formatVersion else {
            throw BackupError.missingFormatVersion
        }
        guard version == ExportFormat.currentVersion else {
            throw BackupError.unsupportedVersion(version)
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)
            guard let date = parseISO8601(string) else {
                throw DecodingError.dataCorruptedError(
                    in: container,
                    debugDescription: "Invalid ISO 8601 timestamp: \(string)"
                )
            }
            return date
        }

        do {
            return try decoder.decode(BackupDocument.self, from: data)
                .keepingFirstEntryOfEachId()
                .convertedToKilograms()
        } catch {
            throw BackupError.invalidJSON(error.localizedDescription)
        }
    }

    /// Parses `data` and builds a pure preview comparing incoming UUIDs against `existing`.
    /// Objects are matched strictly by `id` (UUID), never by name. Untouched standard exercises that
    /// `standardExercises` replaces with the version in the backup count as added.
    public static func previewImport(
        data: Data,
        existing current: GymDataSnapshot,
        standardExercises: StandardExerciseCatalog? = nil,
        keepingVariantIds: Set<UUID> = []
    ) throws -> BackupMergePreview {
        let document = try decode(data)
        let existing =
            standardExercises?.importBase(
                existing: current,
                incoming: document.snapshot,
                keepingVariantIds: keepingVariantIds
            ) ?? current

        let existingGymIDs = Set(existing.gyms.map(\.id))
        let existingExerciseIDs = Set(existing.exercises.map(\.id))
        let existingVariantIDs = Set(existing.variants.map(\.id))
        let existingPlanIDs = Set(existing.plans.map(\.id))
        let existingSessionIDs = Set(existing.sessions.map(\.id))
        let existingBodyWeightIDs = Set(existing.bodyWeights.map(\.id))
        let existingPlannedWorkoutIDs = Set(existing.plannedWorkouts.map(\.id))

        let addedGyms = document.gyms.filter { !existingGymIDs.contains($0.id) }
        let addedExercises = document.exercises.filter { !existingExerciseIDs.contains($0.id) }
        let addedVariants = document.variants.filter { !existingVariantIDs.contains($0.id) }
        let addedPlans = document.plans.filter { !existingPlanIDs.contains($0.id) }
        let addedSessions = document.sessions.filter { !existingSessionIDs.contains($0.id) }
        let addedBodyWeights = document.bodyWeights.filter {
            !existingBodyWeightIDs.contains($0.id)
        }
        let addedPlannedWorkouts = document.plannedWorkouts.filter {
            !existingPlannedWorkoutIDs.contains($0.id)
        }

        return BackupMergePreview(
            document: document,
            addedGyms: addedGyms,
            skippedGymCount: document.gyms.count - addedGyms.count,
            addedExercises: addedExercises,
            skippedExerciseCount: document.exercises.count - addedExercises.count,
            addedVariants: addedVariants,
            skippedVariantCount: document.variants.count - addedVariants.count,
            addedPlans: addedPlans,
            skippedPlanCount: document.plans.count - addedPlans.count,
            addedSessions: addedSessions,
            skippedSessionCount: document.sessions.count - addedSessions.count,
            addedBodyWeights: addedBodyWeights,
            skippedBodyWeightCount: document.bodyWeights.count - addedBodyWeights.count,
            addedPlannedWorkouts: addedPlannedWorkouts,
            skippedPlannedWorkoutCount: document.plannedWorkouts.count - addedPlannedWorkouts.count
        )
    }

    /// Formats a `Date` as a UTC ISO 8601 string.
    public static func formatISO8601UTC(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    /// Parses ISO 8601 timestamps with or without fractional seconds.
    public static func parseISO8601(_ string: String) -> Date? {
        let withFractional = ISO8601DateFormatter()
        withFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFractional.date(from: string) {
            return date
        }
        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        return standard.date(from: string)
    }
}
