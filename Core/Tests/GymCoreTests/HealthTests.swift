import Foundation
import Testing

@testable import GymCore

@Suite("Health records")
struct HealthTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeSession(duration: Int?) -> WorkoutSession {
        WorkoutSession(
            startedAt: start,
            durationSeconds: duration,
            exercises: [
                SessionExercise(
                    variantId: UUID(),
                    sets: Array(repeating: WorkoutSet(type: .working), count: 15)
                )
            ]
        )
    }

    @Test("A workout keeps its record id, start, end and title")
    func workout() throws {
        let session = makeSession(duration: 3600)
        let first = try #require(
            HealthWorkout(
                session: session,
                title: "Push",
                estimatesCalories: false,
                bodyWeights: []
            )
        )
        let second = HealthWorkout(
            session: session,
            title: "Pull",
            estimatesCalories: false,
            bodyWeights: []
        )

        #expect(first.recordId == "justanothergymapp.workout.\(session.id.uuidString.lowercased())")
        #expect(first.recordId == second?.recordId)
        #expect(first.title == "Push")
        #expect(first.start == start)
        #expect(first.end == start.addingTimeInterval(3600))
        #expect(first.activeKilocalories == nil)
    }

    @Test("A workout without a duration is not written", arguments: [nil, 0, -5])
    func missingDuration(duration: Int?) {
        let session = makeSession(duration: duration)
        #expect(
            HealthWorkout(session: session, title: "Push", estimatesCalories: true, bodyWeights: [])
                == nil
        )
    }

    @Test("Calories are only estimated when they are turned on and a body weight exists")
    func calories() {
        let weights = [BodyWeightEntry(measuredAt: start, weight: 80)]
        func kilocalories(_ isOn: Bool, _ weights: [BodyWeightEntry], duration: Int = 3600) -> Int?
        {
            HealthWorkout(
                session: makeSession(duration: duration),
                title: "",
                estimatesCalories: isOn,
                bodyWeights: weights
            )?
            .activeKilocalories
        }
        #expect(kilocalories(true, weights) == 200)
        #expect(kilocalories(true, weights, duration: 7200) == 200)
        #expect(kilocalories(true, []) == nil)
        #expect(kilocalories(false, weights) == nil)
    }

    @Test("Record ids of body weights lead back to the entry")
    func recordIds() {
        let id = UUID()
        #expect(HealthRecordId.bodyWeightEntryId(from: HealthRecordId.bodyWeight(id)) == id)
        #expect(HealthRecordId.bodyWeightEntryId(from: HealthRecordId.workout(id)) == nil)
        #expect(HealthRecordId.bodyWeightEntryId(from: "scale.\(id)") == nil)
        #expect(HealthRecordId.bodyWeightEntryId(from: nil) == nil)
    }

    private func changes(
        _ records: [HealthBodyWeight],
        existing: [BodyWeightEntry] = [],
        ignored: Set<UUID> = []
    ) -> [BodyWeightEntry] {
        HealthBodyWeightImport.changes(from: records, existing: existing, ignoredIds: ignored)
    }

    @Test("Records of other apps are added once and updated by their id")
    func importsRecords() {
        let record = HealthBodyWeight(
            id: UUID(),
            recordId: "scale.1",
            measuredAt: start,
            weight: 78.2
        )
        let entry = BodyWeightEntry(id: record.id, measuredAt: start, weight: 78.2, source: .health)
        #expect(changes([record]) == [entry])
        #expect(changes([record], existing: [entry]).isEmpty)

        let corrected = HealthBodyWeight(id: record.id, measuredAt: start, weight: 77.9)
        #expect(changes([corrected], existing: [entry]).map(\.weight) == [77.9])
    }

    @Test("Own records are restored when the entry is missing but never overwrite it")
    func ownRecords() {
        let entry = BodyWeightEntry(measuredAt: start, weight: 78.2)
        let record = HealthBodyWeight(
            id: UUID(),
            recordId: HealthRecordId.bodyWeight(entry.id),
            measuredAt: start,
            weight: 70
        )
        #expect(changes([record], existing: [entry]).isEmpty)
        #expect(changes([record]) == [BodyWeightEntry(id: entry.id, measuredAt: start, weight: 70)])
        #expect(changes([record], ignored: [entry.id]).isEmpty)
    }

    @Test("The same measurement from another app is not added twice")
    func duplicates() {
        let entry = BodyWeightEntry(measuredAt: start, weight: 78.2)
        func record(after seconds: Double, weight: Double) -> HealthBodyWeight {
            HealthBodyWeight(
                id: UUID(),
                measuredAt: start.addingTimeInterval(seconds),
                weight: weight
            )
        }
        #expect(changes([record(after: 60, weight: 78.21)], existing: [entry]).isEmpty)
        #expect(changes([record(after: 61, weight: 78.2)], existing: [entry]).count == 1)
        #expect(changes([record(after: 0, weight: 78.4)], existing: [entry]).count == 1)
        #expect(changes([record(after: 0, weight: 90), record(after: 5, weight: 90)]).count == 1)
    }

    @Test("Deleted, implausible and missing records change nothing")
    func ignoredRecords() {
        let entry = BodyWeightEntry(measuredAt: start, weight: 78.2, source: .health)
        let record = HealthBodyWeight(id: entry.id, measuredAt: start, weight: 78.2)
        #expect(changes([record], ignored: [entry.id]).isEmpty)
        #expect(changes([HealthBodyWeight(id: UUID(), measuredAt: start, weight: 5)]).isEmpty)
        #expect(changes([], existing: [entry]).isEmpty)
    }

    @Test("The outbox writes new items and changes only what was written before")
    func outboxWrites() {
        var queue = HealthOutbox.Queue()
        let new = UUID()
        let old = UUID()
        queue.didSave(new, isNew: true)
        queue.didSave(old, isNew: false)
        #expect(queue.toWrite == [new])

        queue.finishWriting(new)
        #expect(queue.toWrite.isEmpty)
        queue.didSave(new, isNew: false)
        #expect(queue.toWrite == [new])
    }

    @Test("The outbox deletes only what was written before")
    func outboxDeletes() {
        var queue = HealthOutbox.Queue()
        let written = UUID()
        let unwritten = UUID()
        queue.didSave(written, isNew: true)
        queue.finishWriting(written)
        queue.didSave(unwritten, isNew: true)
        queue.didDelete(written)
        queue.didDelete(unwritten)
        #expect(queue.toDelete == [written])
        #expect(queue.toWrite.isEmpty)

        queue.finishDeleting(written)
        #expect(queue == HealthOutbox.Queue())
    }

    @Test("Turning writing off forgets open work but not what was written")
    func outboxCancel() {
        var queue = HealthOutbox.Queue()
        let id = UUID()
        queue.didSave(id, isNew: true)
        queue.finishWriting(id)
        queue.didSave(id, isNew: false)
        queue.cancelOpenWork()
        #expect(queue.toWrite.isEmpty)
        #expect(queue.written == [id])
    }

    @Test("Everything written or found before can be deleted at once")
    func outboxDeleteAll() {
        var queue = HealthOutbox.Queue()
        let written = UUID()
        let found = UUID()
        queue.didSave(written, isNew: true)
        queue.finishWriting(written)
        queue.find(found)
        let running = UUID()
        queue.didSave(running, isNew: true)
        #expect(queue.hasRecords)
        queue.deleteAll()
        #expect(queue.toWrite.isEmpty)
        #expect(queue.toDelete == [written, found, running])
        #expect(!queue.hasRecords)
    }

    @Test("Only workouts with calories are written again to remove them")
    func outboxRewritesCalories() {
        var outbox = HealthOutbox()
        let with = UUID()
        outbox.finishWritingWorkout(with, withCalories: true)
        outbox.finishWritingWorkout(UUID(), withCalories: false)
        outbox.rewriteWorkoutsWithCalories()
        #expect(outbox.workouts.toWrite == [with])
        outbox.finishWritingWorkout(with, withCalories: false)
        #expect(outbox.workoutsWithCalories.isEmpty)
    }

    @Test("Workouts stored by the beta may all have calories")
    func outboxFromBeta() throws {
        let id = UUID()
        let queue = #"{"toWrite":[],"toDelete":[],"written":["\#(id)"]}"#
        let empty = #"{"toWrite":[],"toDelete":[],"written":[]}"#
        let stored = #"{"workouts":\#(queue),"bodyWeights":\#(empty),"ignoredBodyWeightIds":[]}"#
        let old = try JSONDecoder().decode(HealthOutbox.self, from: Data(stored.utf8))
        #expect(old.workoutsWithCalories == [id])

        var outbox = HealthOutbox()
        outbox.finishWritingWorkout(id, withCalories: false)
        #expect(
            try JSONDecoder().decode(HealthOutbox.self, from: JSONEncoder().encode(outbox))
                == outbox
        )
    }
}
