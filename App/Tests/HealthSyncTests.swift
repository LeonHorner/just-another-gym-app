import Foundation
import GymCore
import Testing

@testable import JustAnotherGymApp

/// Keeps records like Apple Health: one per id.
@MainActor
private final class FakeHealthClient: HealthClient {
    nonisolated let isAvailable: Bool
    var isAllowed = true
    var problem: HealthProblem?
    var onWrite: () -> Void = {}
    private(set) var workouts: [String: HealthWorkout] = [:]
    private(set) var weights: [UUID: BodyWeightEntry] = [:]
    var records: [HealthBodyWeight] = []

    init(isAvailable: Bool = true) {
        self.isAvailable = isAvailable
    }

    private func throwProblem() throws {
        if let problem { throw problem }
    }

    func requestAccess(to feature: HealthFeature) async throws -> Bool {
        try throwProblem()
        return isAllowed
    }

    func write(_ workout: HealthWorkout) async throws {
        try throwProblem()
        workouts[workout.recordId] = workout
        onWrite()
    }

    func deleteWorkout(sessionId: UUID) async throws {
        try throwProblem()
        workouts[HealthRecordId.workout(sessionId)] = nil
    }

    func write(_ entry: BodyWeightEntry) async throws {
        try throwProblem()
        weights[entry.id] = entry
    }

    func deleteBodyWeight(entryId: UUID) async throws {
        try throwProblem()
        weights[entryId] = nil
    }

    func bodyWeights(since start: Date) async throws -> [HealthBodyWeight] {
        records.filter { $0.measuredAt >= start }
    }
}

@Suite("Apple Health sync")
@MainActor
struct HealthSyncTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let store: GymStore
    private let defaults: UserDefaults

    init() throws {
        let fixedNow = now
        defaults = try #require(UserDefaults(suiteName: "health-\(UUID().uuidString)"))
        store = GymStore(
            modelContainer: try ModelContainerFactory.makeContainer(inMemory: true),
            now: { fixedNow },
            userDefaults: defaults
        )
    }

    private func makeSync(_ client: FakeHealthClient) -> HealthSync {
        HealthSync(store: store, client: client, userDefaults: defaults)
    }

    private func makeSession() -> WorkoutSession {
        WorkoutSession(
            startedAt: now.addingTimeInterval(-7200),
            durationSeconds: 3600,
            exercises: [
                SessionExercise(
                    variantId: UUID(),
                    sets: Array(repeating: WorkoutSet(type: .working), count: 15)
                )
            ]
        )
    }

    @Test("Nothing is written before the user turns it on")
    func offByDefault() async {
        let client = FakeHealthClient()
        let health = makeSync(client)
        store.saveSession(makeSession())
        store.saveBodyWeight(BodyWeightEntry(measuredAt: now, weight: 80))
        await health.sync().value
        #expect(health.enabled.isEmpty)
        #expect(client.workouts.isEmpty && client.weights.isEmpty)
    }

    @Test("Only new workouts are written, changes replace them and deleting removes them")
    func workouts() async {
        let client = FakeHealthClient()
        let health = makeSync(client)
        var old = makeSession()
        store.saveSession(old)
        await health.turnOn(.workouts)
        var new = makeSession()
        store.saveSession(new)
        old.durationSeconds = 60
        store.saveSession(old)
        new.durationSeconds = 1800
        store.saveSession(new)
        await health.sync().value

        #expect(client.workouts.count == 1)
        let written = client.workouts[HealthRecordId.workout(new.id)]
        #expect(written?.end == new.startedAt.addingTimeInterval(1800))
        #expect(written?.title == store.workoutTitle(for: new))
        #expect(written?.activeKilocalories == nil)

        store.deleteSession(id: new.id)
        await health.sync().value
        #expect(client.workouts.isEmpty)
    }

    @Test("Calories need their own switch and are turned off with the workouts")
    func calories() async {
        let client = FakeHealthClient()
        let health = makeSync(client)
        store.saveBodyWeight(BodyWeightEntry(measuredAt: now, weight: 80))
        await health.turnOn(.workouts)
        await health.turnOn(.calories)
        store.saveSession(makeSession())
        await health.sync().value
        #expect(client.workouts.values.map(\.activeKilocalories) == [200])

        health.turnOff(.workouts)
        #expect(health.enabled.isEmpty)
    }

    @Test("A denied permission leaves the switch off")
    func denied() async {
        let client = FakeHealthClient()
        client.isAllowed = false
        let health = makeSync(client)
        await health.turnOn(.workouts)
        #expect(health.enabled.isEmpty)
        #expect(health.problem == .denied)
    }

    @Test("Without Apple Health or its entitlement the switch stays off", arguments: [true, false])
    func unavailable(isAvailable: Bool) async {
        let client = FakeHealthClient(isAvailable: isAvailable)
        client.problem = .unavailable
        let health = makeSync(client)
        await health.turnOn(.workouts)
        #expect(health.enabled.isEmpty)
        #expect(health.problem == .unavailable)
    }

    @Test("A failed write keeps the workout and is repeated once after a restart")
    func repeatsFailedWrites() async {
        let client = FakeHealthClient()
        let health = makeSync(client)
        await health.turnOn(.workouts)
        client.problem = .failed
        store.saveSession(makeSession())
        await health.sync().value
        #expect(store.snapshot.sessions.count == 1)
        #expect(store.lastError == nil)
        #expect(health.problem == .failed)
        #expect(client.workouts.isEmpty)

        client.problem = nil
        let restarted = makeSync(client)
        await restarted.sync().value
        #expect(client.workouts.count == 1)
        #expect(restarted.problem == nil)
    }

    @Test("A workout deleted while it is written is removed again")
    func deletedDuringWrite() async {
        let client = FakeHealthClient()
        let health = makeSync(client)
        await health.turnOn(.workouts)
        let session = makeSession()
        client.onWrite = { [store] in store.deleteSession(id: session.id) }
        store.saveSession(session)
        await health.sync().value
        await health.sync().value
        #expect(client.workouts.isEmpty)
    }

    @Test("Body weights of other apps are read once, not written back and stay deleted")
    func readsBodyWeights() async throws {
        let client = FakeHealthClient()
        client.records = [
            HealthBodyWeight(
                id: UUID(),
                recordId: "scale.1",
                measuredAt: now.addingTimeInterval(-60),
                weight: 78.2
            )
        ]
        let health = makeSync(client)
        await health.turnOn(.writeBodyWeight)
        await health.turnOn(.readBodyWeight)
        await health.sync().value

        #expect(store.snapshot.bodyWeights.map(\.source) == [.health])
        #expect(client.weights.isEmpty)

        store.deleteBodyWeight(id: try #require(store.snapshot.bodyWeights.first).id)
        await health.sync().value
        #expect(store.snapshot.bodyWeights.isEmpty)
    }

    @Test("Own body weights are written, changed and deleted")
    func writesBodyWeights() async {
        let client = FakeHealthClient()
        let health = makeSync(client)
        await health.turnOn(.writeBodyWeight)
        var entry = BodyWeightEntry(measuredAt: now, weight: 80)
        store.saveBodyWeight(entry)
        await health.sync().value
        entry.weight = 79.5
        store.saveBodyWeight(entry)
        await health.sync().value
        #expect(client.weights.values.map(\.weight) == [79.5])

        store.deleteBodyWeight(id: entry.id)
        await health.sync().value
        #expect(client.weights.isEmpty)
    }

    @Test("Deleting all data keeps the health data and turns everything off")
    func deleteAllData() async {
        let client = FakeHealthClient()
        let health = makeSync(client)
        await health.turnOn(.workouts)
        store.saveSession(makeSession())
        await health.sync().value
        store.deleteAllData()
        await health.sync().value
        #expect(client.workouts.count == 1)
        #expect(health.enabled.isEmpty)
        #expect(health.hasRecords(of: .workouts))
    }

    @Test("Turning off the workouts keeps or deletes the written ones", arguments: [true, false])
    func turnsOffWorkouts(deletesRecords: Bool) async {
        let client = FakeHealthClient()
        let health = makeSync(client)
        await health.turnOn(.workouts)
        #expect(!health.hasRecords(of: .workouts))
        store.saveSession(makeSession())
        await health.sync().value
        #expect(health.hasRecords(of: .workouts))

        health.turnOff(.workouts, deletingRecords: deletesRecords)
        await health.sync().value
        #expect(client.workouts.isEmpty == deletesRecords)
        #expect(health.hasRecords(of: .workouts) != deletesRecords)
        #expect(store.snapshot.sessions.count == 1)
    }

    @Test("Turning off the calories can remove them from the written workouts")
    func turnsOffCalories() async {
        let client = FakeHealthClient()
        let health = makeSync(client)
        store.saveBodyWeight(BodyWeightEntry(measuredAt: now, weight: 80))
        await health.turnOn(.workouts)
        await health.turnOn(.calories)
        #expect(!health.hasRecords(of: .calories))
        store.saveSession(makeSession())
        await health.sync().value
        #expect(health.hasRecords(of: .calories))

        health.turnOff(.calories, deletingRecords: true)
        await health.sync().value
        #expect(client.workouts.values.map(\.activeKilocalories) == [nil])
        #expect(!health.hasRecords(of: .calories))
        #expect(health.enabled == [.workouts])
    }

    @Test("A workout that is being written is deleted too")
    func turnedOffDuringWrite() async {
        let client = FakeHealthClient()
        let health = makeSync(client)
        await health.turnOn(.workouts)
        await health.turnOn(.calories)
        store.saveBodyWeight(BodyWeightEntry(measuredAt: now, weight: 80))
        client.onWrite = { health.turnOff(.workouts, deletingRecords: true) }
        store.saveSession(makeSession())
        await health.sync().value
        await health.sync().value
        #expect(client.workouts.isEmpty)
    }

    @Test("Weights kept in Apple Health can still be deleted after writing was turned off")
    func deletesKeptWeights() async {
        let client = FakeHealthClient()
        let health = makeSync(client)
        await health.turnOn(.writeBodyWeight)
        store.saveBodyWeight(BodyWeightEntry(measuredAt: now, weight: 80))
        await health.sync().value
        health.turnOff(.writeBodyWeight)
        await health.sync().value
        #expect(client.weights.count == 1)
        #expect(health.hasRecords(of: .writeBodyWeight))

        health.turnOffBodyWeight(deletingRecords: true)
        await health.sync().value
        #expect(client.weights.isEmpty)
        #expect(!health.hasRecords(of: .writeBodyWeight))
    }

    @Test("An earlier answer to delete is not forgotten")
    func keepsOpenDeletion() async {
        let client = FakeHealthClient()
        let health = makeSync(client)
        await health.turnOn(.writeBodyWeight)
        store.saveBodyWeight(BodyWeightEntry(measuredAt: now, weight: 80))
        await health.sync().value
        client.problem = .failed
        health.turnOff(.writeBodyWeight, deletingRecords: true)
        await health.sync().value
        #expect(!health.hasRecords(of: .writeBodyWeight))
        health.turnOffBodyWeight(deletingRecords: false)

        client.problem = nil
        await health.sync().value
        #expect(client.weights.isEmpty)
    }

    @Test(
        "Turning off the body weight can also remove it from Apple Health",
        arguments: [true, false]
    )
    func turnsOffBodyWeight(deletesRecords: Bool) async {
        let client = FakeHealthClient()
        let health = makeSync(client)
        for feature in [HealthFeature.workouts, .calories, .writeBodyWeight] {
            await health.turnOn(feature)
        }
        #expect(!health.hasRecords(of: .writeBodyWeight))
        store.saveBodyWeight(BodyWeightEntry(measuredAt: now, weight: 80))
        await health.sync().value
        #expect(health.hasRecords(of: .writeBodyWeight))

        health.turnOffBodyWeight(deletingRecords: deletesRecords)
        store.deleteAllBodyWeights()
        await health.sync().value
        #expect(health.enabled == [.workouts])
        #expect(store.snapshot.bodyWeights.isEmpty)
        #expect(client.weights.isEmpty == deletesRecords)
    }

    @Test("A failed deletion is repeated even when everything is turned off")
    func repeatsFailedDeletion() async {
        let client = FakeHealthClient()
        let health = makeSync(client)
        await health.turnOn(.writeBodyWeight)
        store.saveBodyWeight(BodyWeightEntry(measuredAt: now, weight: 80))
        await health.sync().value
        client.problem = .failed
        health.turnOffBodyWeight(deletingRecords: true)
        await health.sync().value
        #expect(client.weights.count == 1)

        client.problem = nil
        await makeSync(client).sync().value
        #expect(client.weights.isEmpty)
    }

    @Test("Own records found in Apple Health can be deleted again")
    func deletesFoundRecords() async throws {
        let client = FakeHealthClient()
        let entry = BodyWeightEntry(measuredAt: now, weight: 80)
        try await client.write(entry)
        client.records = [
            HealthBodyWeight(
                id: UUID(),
                recordId: HealthRecordId.bodyWeight(entry.id),
                measuredAt: now,
                weight: 80
            )
        ]
        let health = makeSync(client)
        await health.turnOn(.writeBodyWeight)
        await health.turnOn(.readBodyWeight)
        #expect(store.snapshot.bodyWeights == [entry])

        store.deleteBodyWeight(id: entry.id)
        await health.sync().value
        #expect(client.weights.isEmpty)
    }
}
