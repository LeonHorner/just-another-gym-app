import Foundation

/// Distinguishes warm-up sets (excluded from progression and statistics) from working sets.
public enum SetType: String, Codable, Sendable, CaseIterable, Equatable {
    case warmUp
    case working
}

/// A single logged or planned set within a session exercise.
public struct WorkoutSet: Codable, Sendable, Equatable, Hashable {
    public var type: SetType
    public var weight: Double?
    public var reps: Int?
    public var distanceMeters: Double?
    public var durationSeconds: Int?
    public var rir: Int?

    public init(
        type: SetType,
        weight: Double? = nil,
        reps: Int? = nil,
        distanceMeters: Double? = nil,
        durationSeconds: Int? = nil,
        rir: Int? = nil
    ) {
        self.type = type
        self.weight = weight
        self.reps = reps
        self.distanceMeters = distanceMeters
        self.durationSeconds = durationSeconds
        self.rir = rir
    }
}

/// Execution of one exercise variant inside a workout session.
public struct SessionExercise: Codable, Sendable, Equatable, Hashable {
    public var variantId: UUID
    /// Optional session-level superset group (allows ad-hoc pairing/splitting without changing the plan).
    public var supersetGroup: Int?
    public var note: String?
    public var sets: [WorkoutSet]

    public init(
        variantId: UUID,
        supersetGroup: Int? = nil,
        note: String? = nil,
        sets: [WorkoutSet] = []
    ) {
        self.variantId = variantId
        self.supersetGroup = supersetGroup
        self.note = note
        self.sets = sets
    }
}

/// A recorded workout session. `planVersionId` and `trainingDayId` are `nil` for free workouts.
public struct WorkoutSession: Codable, Sendable, Equatable, Identifiable, Hashable {
    public let id: UUID
    public var planVersionId: UUID?
    public var trainingDayId: UUID?
    public var gymId: UUID?
    /// Name of the planned single workout the session was started from, as it was called then.
    public var name: String?
    public var startedAt: Date
    public var durationSeconds: Int?
    public var exercises: [SessionExercise]

    public init(
        id: UUID = UUID(),
        planVersionId: UUID? = nil,
        trainingDayId: UUID? = nil,
        gymId: UUID? = nil,
        name: String? = nil,
        startedAt: Date,
        durationSeconds: Int? = nil,
        exercises: [SessionExercise] = []
    ) {
        self.id = id
        self.planVersionId = planVersionId
        self.trainingDayId = trainingDayId
        self.gymId = gymId
        self.name = name
        self.startedAt = startedAt
        self.durationSeconds = durationSeconds
        self.exercises = exercises
    }

    /// True when the session was logged without a day of a plan, freely or as a planned single workout.
    public var isFreeWorkout: Bool {
        planVersionId == nil && trainingDayId == nil
    }
}

/// Platform-neutral snapshot of all user training data (used by backup codec, statistics and SwiftData mapper).
/// All weights are in kilograms.
public struct GymDataSnapshot: Sendable, Equatable {
    /// Default unit for workouts without a gym, for statistics and for gyms without an own unit.
    public var weightUnit: WeightUnit
    public var gyms: [Gym]
    public var exercises: [Exercise]
    public var variants: [Variant]
    public var plans: [Plan]
    public var sessions: [WorkoutSession]
    public var bodyWeights: [BodyWeightEntry]
    public var plannedWorkouts: [PlannedWorkout]

    public init(
        weightUnit: WeightUnit = .kg,
        gyms: [Gym] = [],
        exercises: [Exercise] = [],
        variants: [Variant] = [],
        plans: [Plan] = [],
        sessions: [WorkoutSession] = [],
        bodyWeights: [BodyWeightEntry] = [],
        plannedWorkouts: [PlannedWorkout] = []
    ) {
        self.weightUnit = weightUnit
        self.gyms = gyms
        self.exercises = exercises
        self.variants = variants
        self.plans = plans
        self.sessions = sessions
        self.bodyWeights = bodyWeights
        self.plannedWorkouts = plannedWorkouts
    }

    /// Gyms that are offered for a new workout.
    public var activeGyms: [Gym] {
        gyms.filter { !$0.isInactive }
    }
}

extension [WorkoutSession] {
    /// Working sets per session with `variantId`, oldest first, as the previous sets and the basis of suggestions.
    /// Only sessions of `trainingDayId` count, because the exercises done before make days hard to compare. Without
    /// one on that day, or without a day, all sessions count.
    public func workingSetHistory(
        ofVariant variantId: UUID,
        onTrainingDay trainingDayId: UUID?
    ) -> [[WorkoutSet]] {
        let uses = compactMap { session in
            let sets = session.exercises
                .filter { $0.variantId == variantId }
                .flatMap(\.sets)
                .filter { $0.type == .working }
            return sets.isEmpty ? nil : (session: session, sets: sets)
        }
        let sameDay = uses.filter {
            trainingDayId != nil && $0.session.trainingDayId == trainingDayId
        }
        return (sameDay.isEmpty ? uses : sameDay)
            .sorted { $0.session.startedAt < $1.session.startedAt }
            .map(\.sets)
    }
}
