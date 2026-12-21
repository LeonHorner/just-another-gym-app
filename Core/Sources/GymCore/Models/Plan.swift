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

    /// Maps a single target rep count to the closest preset range (used by CSV import).
    public static func preset(forTargetReps target: Int) -> RepRange {
        switch target {
        case ...8:
            return .strength
        case 9...10:
            return .hypertrophy
        case 11...12:
            return .endurance
        default:
            return RepRange(min: Swift.max(1, target - 2), max: target + 2)
        }
    }
}

/// One exercise entry inside a training day of a plan version.
public struct PlanExercise: Codable, Sendable, Equatable, Hashable {
    public var exerciseId: UUID
    public var sets: Int
    public var repRange: RepRange
    public var restSeconds: Int?
    public var supersetGroup: Int?
    public var note: String?

    public init(
        exerciseId: UUID,
        sets: Int,
        repRange: RepRange,
        restSeconds: Int? = nil,
        supersetGroup: Int? = nil,
        note: String? = nil
    ) {
        self.exerciseId = exerciseId
        self.sets = sets
        self.repRange = repRange
        self.restSeconds = restSeconds
        self.supersetGroup = supersetGroup
        self.note = note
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

/// A versioned training plan containing ordered snapshots.
public struct Plan: Codable, Sendable, Equatable, Identifiable, Hashable {
    public let id: UUID
    public var name: String
    public var versions: [PlanVersion]

    public init(id: UUID = UUID(), name: String, versions: [PlanVersion] = []) {
        self.id = id
        self.name = name
        self.versions = versions
    }

    /// Most recently created version of the plan.
    public var latestVersion: PlanVersion? {
        versions.max(by: { $0.createdAt < $1.createdAt }) ?? versions.last
    }
}

/// Computes the next training day in a weekday-independent rotating cycle.
public enum PlanCycle {
    /// Returns the day following the most recently completed session belonging to `planVersion`'s days.
    /// Free workouts (`trainingDayId == nil`) are ignored and do not advance the cycle.
    public static func nextTrainingDay(
        in planVersion: PlanVersion,
        sessions: [WorkoutSession]
    ) -> TrainingDay? {
        guard !planVersion.days.isEmpty else { return nil }
        let dayIDs = Set(planVersion.days.map(\.id))
        let lastPlanSession = sessions
            .filter { session in
                guard let dayID = session.trainingDayId else { return false }
                return dayIDs.contains(dayID)
            }
            .max(by: { $0.startedAt < $1.startedAt })

        guard
            let lastDayID = lastPlanSession?.trainingDayId,
            let lastIndex = planVersion.days.firstIndex(where: { $0.id == lastDayID })
        else {
            return planVersion.days.first
        }

        let nextIndex = (lastIndex + 1) % planVersion.days.count
        return planVersion.days[nextIndex]
    }
}
