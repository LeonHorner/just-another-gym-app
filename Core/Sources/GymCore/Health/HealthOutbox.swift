import Foundation

/// Keeps track of what still has to be written to or deleted from Apple Health or Health Connect, so a failed
/// write can be repeated and never blocks saving in the app.
public struct HealthOutbox: Codable, Sendable, Equatable {
    /// Items of one kind, by the id they have in the app.
    public struct Queue: Codable, Sendable, Equatable {
        public private(set) var toWrite: Set<UUID> = []
        public private(set) var toDelete: Set<UUID> = []
        public private(set) var written: Set<UUID> = []

        public init() {}

        /// New items are written. Changed ones only if they were written before, so that nothing older than the
        /// user's opt-in is added.
        public mutating func didSave(_ id: UUID, isNew: Bool) {
            guard isNew || written.contains(id) else { return }
            toDelete.remove(id)
            toWrite.insert(id)
        }

        public mutating func didDelete(_ id: UUID) {
            toWrite.remove(id)
            if written.contains(id) { toDelete.insert(id) }
        }

        /// Drops an item that cannot be written, for example because it no longer exists.
        public mutating func skip(_ id: UUID) {
            toWrite.remove(id)
        }

        public mutating func finishWriting(_ id: UUID) {
            toWrite.remove(id)
            written.insert(id)
        }

        public mutating func finishDeleting(_ id: UUID) {
            toDelete.remove(id)
            written.remove(id)
        }

        /// Remembers an item that is known to be in the health store, for example after a new installation.
        public mutating func find(_ id: UUID) {
            written.insert(id)
        }

        /// Removes everything that was written before. A write that is running right now can still finish, so open
        /// ones are included.
        public mutating func deleteAll() {
            toDelete = written.union(toWrite)
            toWrite = []
        }

        /// Whether something is in the health store that the user has not deleted yet.
        public var hasRecords: Bool {
            !written.isSubset(of: toDelete)
        }

        /// Forgets open work after the user turned writing off.
        public mutating func cancelOpenWork() {
            toWrite = []
            toDelete = []
        }
    }

    public var workouts = Queue()
    public var bodyWeights = Queue()
    /// Body weights that the user deleted or replaced in the app. They are not read again.
    public var ignoredBodyWeightIds: Set<UUID> = []

    /// Workouts that were written together with an estimate of their calories.
    public private(set) var workoutsWithCalories: Set<UUID> = []

    public init() {}

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        workouts = try container.decode(Queue.self, forKey: .workouts)
        bodyWeights = try container.decode(Queue.self, forKey: .bodyWeights)
        ignoredBodyWeightIds = try container.decode(Set<UUID>.self, forKey: .ignoredBodyWeightIds)
        // Version 1.1.0-beta.2 did not remember it, so every workout may have calories.
        workoutsWithCalories =
            try container.decodeIfPresent(Set<UUID>.self, forKey: .workoutsWithCalories)
            ?? workouts.written
    }

    public mutating func finishWritingWorkout(_ id: UUID, withCalories: Bool) {
        workouts.finishWriting(id)
        if withCalories {
            workoutsWithCalories.insert(id)
        } else {
            workoutsWithCalories.remove(id)
        }
    }

    public mutating func finishDeletingWorkout(_ id: UUID) {
        workouts.finishDeleting(id)
        workoutsWithCalories.remove(id)
    }

    /// Writes the workouts again that have calories, so that the new records come without them.
    public mutating func rewriteWorkoutsWithCalories() {
        for id in workoutsWithCalories.subtracting(workouts.toDelete) {
            workouts.didSave(id, isNew: false)
        }
    }
}
