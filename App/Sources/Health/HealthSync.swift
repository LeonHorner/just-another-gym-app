import Foundation
import GymCore
import Observation

/// Keeps Apple Health in step with workouts and body weights, as far as the user turned it on. Everything runs
/// after saving in the app, so a problem here never blocks or changes a workout.
@MainActor
@Observable
final class HealthSync {
    nonisolated static let featuresKey = "health.features"
    nonisolated static let outboxKey = "health.outbox"
    private static let readPeriod: TimeInterval = 365 * 86_400

    private(set) var enabled: Set<HealthFeature> {
        didSet { userDefaults.set(enabled.map(\.rawValue).sorted(), forKey: Self.featuresKey) }
    }
    private(set) var problem: HealthProblem?

    @ObservationIgnored private var outbox: HealthOutbox {
        didSet { userDefaults.set(try? JSONEncoder().encode(outbox), forKey: Self.outboxKey) }
    }
    /// Writes and reads happen one after the other.
    @ObservationIgnored private var lastSync: Task<Void, Never>?

    private let store: GymStore
    private let client: any HealthClient
    private let userDefaults: UserDefaults

    init(store: GymStore, client: any HealthClient = HealthKitClient(), userDefaults: UserDefaults = .standard) {
        self.store = store
        self.client = client
        self.userDefaults = userDefaults
        let features = userDefaults.stringArray(forKey: Self.featuresKey) ?? []
        enabled = Set(features.compactMap(HealthFeature.init(rawValue:)))
        outbox =
            userDefaults.data(forKey: Self.outboxKey)
            .flatMap { try? JSONDecoder().decode(HealthOutbox.self, from: $0) } ?? HealthOutbox()
        store.onChange = { [weak self] in self?.handle($0) }
    }

    /// Asks for the permission of the feature and turns it on if the user allows it.
    func turnOn(_ feature: HealthFeature) async {
        guard client.isAvailable else {
            problem = .unavailable
            return
        }
        problem = nil
        guard let isAllowed = await attempt({ try await client.requestAccess(to: feature) }) else { return }
        guard isAllowed else {
            problem = .denied
            return
        }
        enabled.insert(feature)
        await sync().value
    }

    func turnOff(_ feature: HealthFeature) {
        enabled.remove(feature)
        switch feature {
        case .workouts:
            enabled.remove(.calories)
            outbox.workouts.cancelOpenWork()
        case .writeBodyWeight:
            outbox.bodyWeights.cancelOpenWork()
        case .calories, .readBodyWeight:
            break
        }
        problem = nil
    }

    /// Whether the app keeps its body weights in Apple Health right now.
    var hasWrittenBodyWeights: Bool {
        enabled.contains(.writeBodyWeight) && !outbox.bodyWeights.written.isEmpty
    }

    /// Stops everything that uses the body weight. With `deletingRecords` the ones written by this app are removed.
    func turnOffBodyWeight(deletingRecords: Bool) {
        var queue = outbox.bodyWeights
        for feature in [HealthFeature.calories, .readBodyWeight, .writeBodyWeight] {
            turnOff(feature)
        }
        if deletingRecords {
            queue.deleteAll()
            outbox.bodyWeights = queue
            sync()
        }
    }

    /// Repeats failed writes and reads new body weights.
    @discardableResult
    func sync() -> Task<Void, Never> {
        let previous = lastSync
        let task = Task {
            await previous?.value
            await exchange()
        }
        lastSync = task
        return task
    }

    private func exchange() async {
        guard !enabled.isEmpty || !outbox.bodyWeights.toDelete.isEmpty else { return }
        guard client.isAvailable else {
            problem = .unavailable
            return
        }
        problem = nil
        // One item that cannot be written does not hold up the others.
        if enabled.contains(.workouts) {
            for id in outbox.workouts.toDelete {
                await attempt {
                    try await client.deleteWorkout(sessionId: id)
                    outbox.workouts.finishDeleting(id)
                }
            }
            for id in outbox.workouts.toWrite {
                await write(id, in: \.workouts, current: { healthWorkout(id) }, using: client.write)
            }
        }
        // The user can ask for these while turning the feature off.
        for id in outbox.bodyWeights.toDelete {
            await attempt {
                try await client.deleteBodyWeight(entryId: id)
                outbox.bodyWeights.finishDeleting(id)
            }
        }
        if enabled.contains(.writeBodyWeight) {
            for id in outbox.bodyWeights.toWrite {
                await write(id, in: \.bodyWeights, current: { bodyWeight(id) }, using: client.write)
            }
        }
        if enabled.contains(.readBodyWeight) {
            await attempt { try await readBodyWeights() }
        }
    }

    /// The user can change or delete the item while it is being written.
    private func write<Item: Equatable & Sendable>(
        _ id: UUID,
        in queue: WritableKeyPath<HealthOutbox, HealthOutbox.Queue>,
        current: () -> Item?,
        using write: @Sendable (Item) async throws -> Void
    ) async {
        guard let item = current() else {
            outbox[keyPath: queue].skip(id)
            return
        }
        guard await attempt({ try await write(item) }) != nil else { return }
        outbox[keyPath: queue].finishWriting(id)
        let latest = current()
        if latest == nil {
            outbox[keyPath: queue].didDelete(id)
        } else if latest != item {
            outbox[keyPath: queue].didSave(id, isNew: false)
        }
    }

    private func readBodyWeights() async throws {
        let records = try await client.bodyWeights(since: store.now().addingTimeInterval(-Self.readPeriod))
        // Lets later changes and deletions reach records from an earlier installation of the app.
        for id in records.compactMap({ HealthRecordId.bodyWeightEntryId(from: $0.recordId) }) {
            outbox.bodyWeights.find(id)
        }
        store.importBodyWeights(
            HealthBodyWeightImport.changes(
                from: records,
                existing: store.snapshot.bodyWeights,
                ignoredIds: outbox.ignoredBodyWeightIds
            )
        )
    }

    private func healthWorkout(_ id: UUID) -> HealthWorkout? {
        store.snapshot.sessions.first { $0.id == id }.flatMap { session in
            HealthWorkout(
                session: session,
                title: store.workoutTitle(for: session),
                estimatesCalories: enabled.contains(.calories),
                bodyWeights: store.snapshot.bodyWeights
            )
        }
    }

    /// Entries that were read from Apple Health are not written back.
    private func bodyWeight(_ id: UUID) -> BodyWeightEntry? {
        store.snapshot.bodyWeights.first { $0.id == id && $0.source == nil }
    }

    private func handle(_ change: GymStoreChange) {
        switch change {
        case .sessionSaved(let id, let isNew):
            guard enabled.contains(.workouts) else { return }
            outbox.workouts.didSave(id, isNew: isNew)
        case .sessionDeleted(let id):
            guard enabled.contains(.workouts) else { return }
            outbox.workouts.didDelete(id)
        case .bodyWeightSaved(let id, let isNew):
            guard enabled.contains(.writeBodyWeight) else { return }
            outbox.bodyWeights.didSave(id, isNew: isNew)
        case .bodyWeightDeleted(let id):
            outbox.ignoredBodyWeightIds.insert(id)
            if enabled.contains(.writeBodyWeight) { outbox.bodyWeights.didDelete(id) }
        // Deleting everything in the app leaves the health data alone, so it is only forgotten here.
        case .allSessionsDeleted:
            outbox.workouts = HealthOutbox.Queue()
        case .allDataDeleted:
            enabled = []
            outbox = HealthOutbox()
        }
        sync()
    }

    @discardableResult
    private func attempt<T>(_ work: () async throws -> T) async -> T? {
        do {
            return try await work()
        } catch {
            problem = error as? HealthProblem ?? .failed
            return nil
        }
    }
}
