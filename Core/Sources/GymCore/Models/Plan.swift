import Foundation

/// Inclusive target repetition range for double progression.
public struct RepRange: Codable, Sendable, Equatable, Hashable {
    public var min: Int
    public var max: Int

    public init(min: Int, max: Int) {
        precondition(min >= 1, "RepRange.min must be at least 1")
        precondition(max >= min, "RepRange.max must be greater than or equal to min")
        self.min = min
        self.max = max
    }

    public static let strength = RepRange(min: 6, max: 10)
    public static let hypertrophy = RepRange(min: 8, max: 12)
    public static let endurance = RepRange(min: 10, max: 15)

    /// Standard presets offered when creating or editing a plan exercise.
    public static let presets: [RepRange] = [.strength, .hypertrophy, .endurance]
}

/// One exercise entry inside a training day of a plan version.
public struct PlanExercise: Codable, Sendable, Equatable, Hashable {
    public var exerciseId: UUID
    public var sets: Int
    public var repRange: RepRange
    public var restSeconds: Int?
    public var supersetGroup: Int?
    public var note: String?
    /// Warm-up sets a workout starts with, in addition to the working `sets`.
    public var warmUpSets: Int

    public init(
        exerciseId: UUID,
        sets: Int,
        repRange: RepRange,
        restSeconds: Int? = nil,
        supersetGroup: Int? = nil,
        note: String? = nil,
        warmUpSets: Int = 0
    ) {
        self.exerciseId = exerciseId
        self.sets = sets
        self.repRange = repRange
        self.restSeconds = restSeconds
        self.supersetGroup = supersetGroup
        self.note = note
        self.warmUpSets = warmUpSets
    }

    private enum CodingKeys: String, CodingKey {
        case exerciseId
        case sets
        case repRange
        case restSeconds
        case supersetGroup
        case note
        case warmUpSets
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        exerciseId = try container.decode(UUID.self, forKey: .exerciseId)
        sets = try container.decode(Int.self, forKey: .sets)
        repRange = try container.decode(RepRange.self, forKey: .repRange)
        restSeconds = try container.decodeIfPresent(Int.self, forKey: .restSeconds)
        supersetGroup = try container.decodeIfPresent(Int.self, forKey: .supersetGroup)
        note = try container.decodeIfPresent(String.self, forKey: .note)
        // Optional so that backups written before planned warm-up sets stay importable.
        warmUpSets = try container.decodeIfPresent(Int.self, forKey: .warmUpSets) ?? 0
    }
}

/// A named day in a rotating training plan (e.g., Push, Legs, Pull).
public struct TrainingDay: Codable, Sendable, Equatable, Identifiable, Hashable {
    public let id: UUID
    public var name: String
    public var exercises: [PlanExercise]

    public init(id: UUID = UUID(), name: String, exercises: [PlanExercise] = []) {
        self.id = id
        self.name = name
        self.exercises = exercises
    }
}

/// Immutable snapshot of a plan at a given point in time.
public struct PlanVersion: Codable, Sendable, Equatable, Identifiable, Hashable {
    public let id: UUID
    public var createdAt: Date
    public var reason: String?
    public var days: [TrainingDay]

    public init(
        id: UUID = UUID(),
        createdAt: Date,
        reason: String? = nil,
        days: [TrainingDay] = []
    ) {
        self.id = id
        self.createdAt = createdAt
        self.reason = reason
        self.days = days
    }
}

/// A training day that was left out of one cycle without logging a session.
public struct SkippedTrainingDay: Codable, Sendable, Equatable, Identifiable, Hashable {
    public let id: UUID
    public var trainingDayId: UUID
    public var skippedAt: Date

    public init(id: UUID = UUID(), trainingDayId: UUID, skippedAt: Date) {
        self.id = id
        self.trainingDayId = trainingDayId
        self.skippedAt = skippedAt
    }
}

/// A versioned training plan containing ordered snapshots.
public struct Plan: Codable, Sendable, Equatable, Identifiable, Hashable {
    public let id: UUID
    public var name: String
    public var versions: [PlanVersion]
    public var skippedDays: [SkippedTrainingDay]
    /// Planned number of cycles; nil for a plan without an end.
    public var durationCycles: Int?

    public init(
        id: UUID = UUID(),
        name: String,
        versions: [PlanVersion] = [],
        skippedDays: [SkippedTrainingDay] = [],
        durationCycles: Int? = nil
    ) {
        self.id = id
        self.name = name
        self.versions = versions
        self.skippedDays = skippedDays
        self.durationCycles = durationCycles
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case versions
        case skippedDays
        case durationCycles
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        versions = try container.decode([PlanVersion].self, forKey: .versions)
        // Optional so that backups written before cycle tracking stay importable.
        skippedDays =
            try container.decodeIfPresent([SkippedTrainingDay].self, forKey: .skippedDays) ?? []
        durationCycles = try container.decodeIfPresent(Int.self, forKey: .durationCycles)
    }

    /// Most recently created version of the plan.
    public var latestVersion: PlanVersion? {
        versions.max(by: { $0.createdAt < $1.createdAt }) ?? versions.last
    }
}

extension Collection where Element == Plan {
    /// Plan whose latest version was created last; the first one wins a tie.
    public var newest: Plan? {
        self.max {
            ($0.latestVersion?.createdAt ?? .distantPast)
                < ($1.latestVersion?.createdAt ?? .distantPast)
        }
    }
}
