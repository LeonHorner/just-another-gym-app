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

        /// Removes everything that was written before.
        public mutating func deleteAll() {
            toWrite = []
            toDelete = written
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

    public init() {}
}
