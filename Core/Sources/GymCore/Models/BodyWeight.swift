import Foundation

/// Where a body weight entry comes from.
public enum BodyWeightSource: String, Codable, Sendable, Equatable {
    /// Read from Apple Health or Health Connect. The id of the entry is the id of the record there.
    case health
}

/// A measured body weight.
public struct BodyWeightEntry: Codable, Sendable, Equatable, Identifiable, Hashable {
    public let id: UUID
    public var measuredAt: Date
    /// Body weight in kilograms.
    public var weight: Double
    /// Nil for an entry made in the app.
    public var source: BodyWeightSource?

    public init(
        id: UUID = UUID(),
        measuredAt: Date,
        weight: Double,
        source: BodyWeightSource? = nil
    ) {
        self.id = id
        self.measuredAt = measuredAt
        self.weight = weight
        self.source = source
    }

    /// Weights in kilograms that can be logged.
    public static let validWeights: ClosedRange<Double> = 20...500

    public static func isValid(weight: Double) -> Bool {
        weight.isFinite && validWeights.contains(weight)
    }
}

/// Time span of the body weight history.
public enum BodyWeightPeriod: Sendable, CaseIterable, Equatable {
    case fourWeeks
    case twelveWeeks
    case all

    var days: Int? {
        switch self {
        case .fourWeeks: return 28
        case .twelveWeeks: return 84
        case .all: return nil
        }
    }
}

/// Queries on logged body weights. The entries can have any order.
public enum BodyWeightLog {
    /// The newest entry, or with `date` the newest one that is not later.
    public static func latest(in entries: [BodyWeightEntry], notAfter date: Date? = nil)
        -> BodyWeightEntry?
    {
        entries
            .filter { entry in date.map { entry.measuredAt <= $0 } ?? true }
            .max { $0.measuredAt < $1.measuredAt }
    }

    /// Entries of the period before `now`, oldest first.
    public static func entries(
        _ entries: [BodyWeightEntry],
        in period: BodyWeightPeriod,
        now: Date
    ) -> [BodyWeightEntry] {
        let start = period.days.map { now.addingTimeInterval(-Double($0) * 86_400) }
        return
            entries
            .filter { entry in start.map { entry.measuredAt >= $0 } ?? true }
            .sorted { $0.measuredAt < $1.measuredAt }
    }

    /// Difference in kilograms between the last and the first entry of the period, or nil with fewer than two.
    public static func change(in entries: [BodyWeightEntry], period: BodyWeightPeriod, now: Date)
        -> Double?
    {
        let relevant = self.entries(entries, in: period, now: now)
        guard relevant.count > 1, let first = relevant.first, let last = relevant.last else {
            return nil
        }
        return last.weight - first.weight
    }

    /// The entry to use for a workout: the one measured closest to its end, before or after it.
    public static func entry(forWorkoutEndingAt end: Date, in entries: [BodyWeightEntry])
        -> BodyWeightEntry?
    {
        entries.min {
            abs($0.measuredAt.timeIntervalSince(end)) < abs($1.measuredAt.timeIntervalSince(end))
        }
    }

    /// Kilograms moved in total including the body, or nil when the body weight says nothing about the load.
    public static func totalLoad(kind: WeightKind, loggedWeight: Double?, bodyWeight: Double)
        -> Double?
    {
        switch kind {
        case .absolute: return nil
        case .bodyweight: return bodyWeight
        case .added: return bodyWeight + (loggedWeight ?? 0)
        case .assisted: return max(0, bodyWeight - (loggedWeight ?? 0))
        }
    }
}

/// Rough estimate of the energy used by strength training, without any measurement.
public enum WorkoutEnergyEstimator {
    /// Metabolic equivalent of resistance training with multiple exercises and 8 to 15 repetitions
    /// (Compendium of Physical Activities, code 02054).
    static let strengthTrainingMET = 3.5

    /// One metabolic equivalent is the energy used at rest, about 1 kcal per kilogram and hour. It is
    /// subtracted, because active energy does not contain it.
    static let restingMET = 1.0

    /// Most time that counts per logged set, averaged over the whole workout, so that waiting does not add energy.
    static let maximumSecondsPerSet = 240

    /// Active kilocalories as a whole number, or nil without a usable duration, set or body weight.
    /// - Parameter setCount: All logged sets, warm-up sets included, because they take time as well.
    static func activeKilocalories(durationSeconds: Int?, setCount: Int, bodyWeight: Double) -> Int?
    {
        guard let durationSeconds, durationSeconds > 0, BodyWeightEntry.isValid(weight: bodyWeight)
        else { return nil }
        let countedSeconds = min(durationSeconds, setCount * maximumSecondsPerSet)
        let hours = Double(countedSeconds) / 3600
        let kilocalories = Int(((strengthTrainingMET - restingMET) * bodyWeight * hours).rounded())
        return kilocalories > 0 ? kilocalories : nil
    }

    /// The estimate for a workout, or nil without a usable duration, set or body weight.
    public static func estimate(
        for session: WorkoutSession,
        bodyWeights: [BodyWeightEntry]
    ) -> WorkoutEnergyEstimate? {
        let end = session.startedAt.addingTimeInterval(Double(session.durationSeconds ?? 0))
        guard let entry = BodyWeightLog.entry(forWorkoutEndingAt: end, in: bodyWeights),
            let kilocalories = activeKilocalories(
                durationSeconds: session.durationSeconds,
                setCount: session.exercises.reduce(0) { $0 + $1.sets.count },
                bodyWeight: entry.weight
            )
        else { return nil }
        return WorkoutEnergyEstimate(
            kilocalories: kilocalories,
            bodyWeight: entry,
            isBodyWeightOutdated: abs(end.timeIntervalSince(entry.measuredAt)) > outdatedAfter
        )
    }

    /// A body weight further away from the workout than 30 days makes the estimate less accurate.
    private static let outdatedAfter: TimeInterval = 30 * 86_400
}

/// Estimated active energy of a workout and the body weight it is based on.
public struct WorkoutEnergyEstimate: Sendable, Equatable {
    public let kilocalories: Int
    public let bodyWeight: BodyWeightEntry
    public let isBodyWeightOutdated: Bool
}
