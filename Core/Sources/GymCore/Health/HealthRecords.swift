import Foundation

/// A completed workout as it is written to Apple Health or Health Connect.
public struct HealthWorkout: Sendable, Equatable {
    /// Stays the same for every write of a workout, so the health store replaces it instead of adding a second one.
    public let recordId: String
    public let title: String
    public let start: Date
    public let end: Date
    /// Estimated, never measured. Nil without a body weight or when the user did not turn it on.
    public let activeKilocalories: Int?

    /// Nil for a session without a duration, because its end is unknown.
    public init?(
        session: WorkoutSession,
        title: String,
        estimatesCalories: Bool,
        bodyWeights: [BodyWeightEntry]
    ) {
        guard let duration = session.durationSeconds, duration > 0 else { return nil }
        let end = session.startedAt.addingTimeInterval(Double(duration))
        recordId = HealthRecordId.workout(session.id)
        self.title = title
        start = session.startedAt
        self.end = end
        activeKilocalories =
            estimatesCalories
            ? WorkoutEnergyEstimator.activeKilocalories(
                durationSeconds: duration,
                bodyWeight: BodyWeightLog.entry(forWorkoutEndingAt: end, in: bodyWeights)?.weight
            )
            : nil
    }
}

/// Ids that the app gives its own records in Apple Health and Health Connect.
public enum HealthRecordId {
    private static let workoutPrefix = "justanothergymapp.workout."
    private static let bodyWeightPrefix = "justanothergymapp.weight."

    public static func workout(_ sessionId: UUID) -> String {
        workoutPrefix + sessionId.uuidString.lowercased()
    }

    public static func bodyWeight(_ entryId: UUID) -> String {
        bodyWeightPrefix + entryId.uuidString.lowercased()
    }

    /// The entry a body weight record was written for, or nil for a record of another app.
    public static func bodyWeightEntryId(from recordId: String?) -> UUID? {
        guard let recordId, recordId.hasPrefix(bodyWeightPrefix) else { return nil }
        return UUID(uuidString: String(recordId.dropFirst(bodyWeightPrefix.count)))
    }
}

/// A body weight read from Apple Health or Health Connect.
public struct HealthBodyWeight: Sendable, Equatable {
    /// Id that the health store gave the record.
    public let id: UUID
    /// Id that the writing app gave the record.
    public let recordId: String?
    public let measuredAt: Date
    /// Body weight in kilograms.
    public let weight: Double

    public init(id: UUID, recordId: String? = nil, measuredAt: Date, weight: Double) {
        self.id = id
        self.recordId = recordId
        self.measuredAt = measuredAt
        self.weight = weight
    }
}

public enum HealthBodyWeightImport {
    /// Records this close together with the same weight are one measurement that several apps wrote.
    private static let duplicateInterval: TimeInterval = 60
    private static let duplicateWeight = 0.05

    /// Entries to add or to replace by id. Missing records never remove an entry, because a health store also
    /// returns nothing when reading is not allowed.
    /// - Parameter ignoredIds: Entries that the user deleted or replaced in the app.
    public static func changes(
        from records: [HealthBodyWeight],
        existing: [BodyWeightEntry],
        ignoredIds: Set<UUID>
    ) -> [BodyWeightEntry] {
        var entries = Dictionary(
            existing.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var changes: [BodyWeightEntry] = []
        for record in records.sorted(by: { $0.measuredAt < $1.measuredAt }) {
            let ownId = HealthRecordId.bodyWeightEntryId(from: record.recordId)
            let entry = BodyWeightEntry(
                id: ownId ?? record.id,
                measuredAt: record.measuredAt,
                weight: record.weight,
                source: ownId == nil ? .health : nil
            )
            guard BodyWeightEntry.isValid(weight: entry.weight), !ignoredIds.contains(entry.id)
            else { continue }
            if let known = entries[entry.id] {
                // The app is the source of its own entries; records of other apps can change.
                guard ownId == nil, known != entry else { continue }
            } else if entries.values.contains(where: { isSameMeasurement($0, entry) }) {
                continue
            }
            entries[entry.id] = entry
            changes.append(entry)
        }
        return changes
    }

    private static func isSameMeasurement(_ first: BodyWeightEntry, _ second: BodyWeightEntry)
        -> Bool
    {
        abs(first.measuredAt.timeIntervalSince(second.measuredAt)) <= duplicateInterval
            && abs(first.weight - second.weight) < duplicateWeight
    }
}
