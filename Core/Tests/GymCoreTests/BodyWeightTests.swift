import Foundation
import Testing

@testable import GymCore

@Suite("Body weight")
struct BodyWeightTests {
    private let now = Date(timeIntervalSince1970: 1_798_099_200)

    private func entry(daysAgo: Double, _ weight: Double) -> BodyWeightEntry {
        BodyWeightEntry(measuredAt: now.addingTimeInterval(-daysAgo * 86_400), weight: weight)
    }

    @Test("latest is the newest entry regardless of the order")
    func latest() {
        let entries = [entry(daysAgo: 3, 80), entry(daysAgo: 1, 79), entry(daysAgo: 7, 81)]
        #expect(BodyWeightLog.latest(in: entries)?.weight == 79)
        #expect(BodyWeightLog.latest(in: []) == nil)
    }

    @Test("a period includes its first moment and sorts oldest first")
    func period() {
        let entries = [entry(daysAgo: 0, 78), entry(daysAgo: 28, 80), entry(daysAgo: 29, 81)]
        #expect(BodyWeightLog.entries(entries, in: .fourWeeks, now: now).map(\.weight) == [80, 78])
        #expect(BodyWeightLog.entries(entries, in: .all, now: now).count == 3)
    }

    @Test("the change needs two entries in the period")
    func change() {
        let entries = [entry(daysAgo: 0, 78), entry(daysAgo: 28, 80.5), entry(daysAgo: 100, 90)]
        #expect(BodyWeightLog.change(in: entries, period: .twelveWeeks, now: now) == -2.5)
        #expect(BodyWeightLog.change(in: [entries[0]], period: .all, now: now) == nil)
    }

    @Test("a workout uses the weight measured closest to its end")
    func weightForWorkout() {
        let entries = [entry(daysAgo: 10, 80), entry(daysAgo: 5, 79), entry(daysAgo: 1, 78)]
        func weight(daysAgo: Double, _ entries: [BodyWeightEntry]) -> Double? {
            BodyWeightLog.entry(
                forWorkoutEndingAt: now.addingTimeInterval(-daysAgo * 86_400),
                in: entries
            )?.weight
        }
        #expect(weight(daysAgo: 5, entries) == 79)
        #expect(weight(daysAgo: 4, entries) == 79)
        #expect(weight(daysAgo: 2, entries) == 78)
        #expect(weight(daysAgo: 20, entries) == 80)
        #expect(weight(daysAgo: 0, []) == nil)
    }

    @Test(
        "an estimate names a body weight that is more than 30 days away",
        arguments: [(0.0, false), (30, false), (31, true)]
    )
    func outdatedWeight(daysAgo: Double, isOutdated: Bool) {
        let weight = BodyWeightEntry(
            measuredAt: now.addingTimeInterval(-daysAgo * 86_400),
            weight: 80
        )
        func estimate(_ entries: [BodyWeightEntry]) -> WorkoutEnergyEstimate? {
            WorkoutEnergyEstimator.estimate(
                for: workout(warmUpSets: 0, workingSets: 15),
                bodyWeights: entries
            )
        }
        #expect(estimate([weight])?.kilocalories == 200)
        #expect(estimate([weight])?.bodyWeight == weight)
        #expect(estimate([weight])?.isBodyWeightOutdated == isOutdated)
        #expect(estimate([]) == nil)
        // A weight logged right after the workout replaces the old one.
        let new = BodyWeightEntry(measuredAt: now.addingTimeInterval(60), weight: 60)
        #expect(estimate([weight, new])?.bodyWeight == (daysAgo == 0 ? weight : new))
    }

    @Test(
        "estimates active calories from duration and body weight",
        arguments: [
            (3600, 80.0, 200), (2700, 80, 150), (3600, 20, 50), (3600, 500, 1250),
            (3599, 78.2, 195),
        ]
    )
    func calories(seconds: Int, weight: Double, expected: Int) {
        #expect(
            WorkoutEnergyEstimator.activeKilocalories(
                durationSeconds: seconds,
                setCount: 15,
                bodyWeight: weight
            ) == expected
        )
    }

    @Test(
        "counts at most four minutes per set over the whole workout",
        arguments: [
            (15, 1800, 100), (15, 3240, 180), (15, 3600, 200), (15, 3960, 200), (15, 36_000, 200),
            (1, 3600, 13), (0, 3600, nil),
        ] as [(Int, Int, Int?)]
    )
    func longBreaks(sets: Int, seconds: Int, expected: Int?) {
        #expect(
            WorkoutEnergyEstimator.activeKilocalories(
                durationSeconds: seconds,
                setCount: sets,
                bodyWeight: 80
            ) == expected
        )
    }

    @Test("warm-up sets and the sets of all exercises count for the longest time")
    func countedSets() {
        let weights = [BodyWeightEntry(measuredAt: now, weight: 80)]
        let session = workout(warmUpSets: 1, workingSets: 2, exercises: 2)
        #expect(
            WorkoutEnergyEstimator.estimate(for: session, bodyWeights: weights)?.kilocalories == 80
        )
    }

    /// A workout of one hour that ends now.
    private func workout(warmUpSets: Int, workingSets: Int, exercises: Int = 1) -> WorkoutSession {
        let sets =
            Array(repeating: WorkoutSet(type: .warmUp), count: warmUpSets)
            + Array(repeating: WorkoutSet(type: .working), count: workingSets)
        return WorkoutSession(
            startedAt: now.addingTimeInterval(-3600),
            durationSeconds: 3600,
            exercises: (0..<exercises).map { _ in SessionExercise(variantId: UUID(), sets: sets) }
        )
    }

    @Test(
        "estimates nothing without a usable duration or body weight",
        arguments: [
            (nil, 80), (0, 80), (-1, 80), (3600, 19.9), (3600, 500.1), (1, 20),
        ] as [(Int?, Double)]
    )
    func noCalories(seconds: Int?, weight: Double) {
        #expect(
            WorkoutEnergyEstimator.activeKilocalories(
                durationSeconds: seconds,
                setCount: 15,
                bodyWeight: weight
            ) == nil
        )
    }

    @Test(
        "the total load contains the body only where it is moved",
        arguments: [
            (.absolute, 60, nil), (.bodyweight, nil, 80), (.added, 20, 100), (.added, nil, 80),
            (.assisted, 25, 55), (.assisted, 90, 0),
        ] as [(WeightKind, Double?, Double?)]
    )
    func totalLoad(kind: WeightKind, logged: Double?, expected: Double?) {
        #expect(
            BodyWeightLog.totalLoad(kind: kind, loggedWeight: logged, bodyWeight: 80) == expected
        )
    }

    @Test("a backup keeps body weights and merges them by id")
    func backup() throws {
        let own = entry(daysAgo: 1, 78.2)
        var fromHealth = entry(daysAgo: 2, 78.5)
        fromHealth.source = .health
        let data = try BackupCodec.export(
            snapshot: GymDataSnapshot(bodyWeights: [own, fromHealth]),
            exportedAt: now
        )
        #expect(try BackupCodec.decode(data).snapshot.bodyWeights == [own, fromHealth])

        var changed = own
        changed.weight = 70
        let existing = GymDataSnapshot(bodyWeights: [changed])
        let preview = try BackupCodec.previewImport(data: data, existing: existing)
        #expect(preview.addedBodyWeights == [fromHealth])
        #expect(preview.totalAdditions == 1)
        #expect(preview.totalSkipped == 1)
        #expect(
            BackupCodec.applyImport(preview: preview, to: existing).bodyWeights.map(\.weight) == [
                70, 78.5,
            ]
        )
    }

    @Test("converts body weights of a backup in pounds")
    func poundBackup() throws {
        let json = """
            {"formatVersion":1,"exportedAt":"2026-12-24T08:00:00Z","weightUnit":"lb",
            "bodyWeights":[{"id":"66666666-6666-6666-6666-666666666666","measuredAt":"2026-12-24T07:00:00Z","weight":100}]}
            """
        let weight = try #require(BackupCodec.decode(Data(json.utf8)).bodyWeights.first?.weight)
        #expect(abs(weight - 45.359237) < 1e-9)
    }
}
