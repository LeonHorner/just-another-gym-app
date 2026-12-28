import Testing

@testable import GymCore

@Suite("Set comparison")
struct SetComparisonTests {
    private func set(_ weight: Double?, _ reps: Int?, type: SetType = .working) -> WorkoutSet {
        WorkoutSet(type: type, weight: weight, reps: reps)
    }

    private func result(
        _ set: WorkoutSet,
        _ previous: WorkoutSet,
        kind: WeightKind = .absolute
    ) -> SetComparison.Result? {
        StatisticsEngine.compareSets(set, previous: previous, kind: kind)?.result
    }

    @Test(
        "the estimated 10RM is the weight for ten repetitions",
        arguments: [(60, 10, 60), (60, 12, 63), (62.5, 9, 60.9375), (100, 1, 75)]
            as [(Double, Int, Double)]
    )
    func estimated10RM(weight: Double, reps: Int, expected: Double) throws {
        let tenRM = try #require(
            StatisticsEngine.estimated10RM(of: set(weight, reps), kind: .absolute)
        )
        #expect(WeightMath.areEqual(tenRM, expected))
    }

    @Test("without an absolute weight and repetitions there is no 10RM")
    func no10RM() {
        #expect(StatisticsEngine.estimated10RM(of: set(0, 10), kind: .absolute) == nil)
        #expect(StatisticsEngine.estimated10RM(of: set(nil, 10), kind: .absolute) == nil)
        #expect(StatisticsEngine.estimated10RM(of: set(60, 0), kind: .absolute) == nil)
        #expect(StatisticsEngine.estimated10RM(of: set(60, nil), kind: .absolute) == nil)
        #expect(StatisticsEngine.estimated10RM(of: set(10, 10), kind: .added) == nil)
        #expect(StatisticsEngine.estimated10RM(of: set(10, 10), kind: .assisted) == nil)
        #expect(StatisticsEngine.estimated10RM(of: set(10, 10), kind: .bodyweight) == nil)
    }

    @Test("a warm-up set has no 10RM")
    func no10RMOfWarmUp() {
        #expect(
            StatisticsEngine.estimated10RM(of: set(40, 8, type: .warmUp), kind: .absolute) == nil
        )
    }

    @Test(
        "equivalent repetitions are the nearest whole number",
        arguments: [
            (60, 12, 62.5, 10),  // 10.3
            (60, 10, 65, 7),  // 6.9
            (60, 12, 55, 16),  // 15.8
            (60, 12, 60, 12),
            (100, 1, 100, 1),
            (100, 1, 95, 2),  // 1.6
            (50, 5, 80, 0),
            (60, 0, 60, nil),
            (0, 10, 60, nil),
            (60, 10, 0, nil),
        ] as [(Double, Int, Double, Int?)]
    )
    func equivalentReps(weight: Double, reps: Int, newWeight: Double, expected: Int?) {
        #expect(
            StatisticsEngine.equivalentReps(weight: weight, reps: reps, newWeight: newWeight)
                == expected
        )
    }

    @Test("a set with another weight is compared by its equivalent repetitions")
    func otherWeight() throws {
        let previous = set(60, 12)
        #expect(result(set(62.5, 9), previous) == .lower)
        #expect(result(set(62.5, 10), previous) == .equal)
        #expect(result(set(62.5, 11), previous) == .better)

        let better = StatisticsEngine.compareSets(
            set(62.5, 11),
            previous: previous,
            kind: .absolute
        )
        let difference = try #require(better?.tenRMDifference)
        #expect(WeightMath.areEqual(difference, 1.0625))
    }

    @Test(
        "a set with the same weight is compared by its repetitions",
        arguments: WeightKind.allCases
    )
    func sameWeight(kind: WeightKind) {
        let weight: Double? = kind == .bodyweight ? nil : 10
        #expect(result(set(weight, 7), set(weight, 8), kind: kind) == .lower)
        #expect(result(set(weight, 8), set(weight, 8), kind: kind) == .equal)
        #expect(result(set(weight, 9), set(weight, 8), kind: kind) == .better)
    }

    @Test("a bodyweight set shows the difference in repetitions only")
    func bodyweightDifference() {
        #expect(
            StatisticsEngine.compareSets(set(nil, 9), previous: set(nil, 7), kind: .bodyweight)
                == SetComparison(result: .better, tenRMDifference: nil, repsDifference: 2)
        )
    }

    @Test("one repetition at the same weight is equal, two are better")
    func singleRepetition() {
        #expect(result(set(100, 1), set(100, 1)) == .equal)
        #expect(result(set(100, 2), set(100, 1)) == .better)
    }

    @Test("any repetition is better when the weight is much heavier")
    func muchHeavier() {
        #expect(result(set(80, 1), set(50, 5)) == .better)
    }

    @Test("sets that cannot be compared have no result")
    func notComparable() {
        #expect(result(set(12.5, 8), set(10, 8), kind: .added) == nil)
        #expect(result(set(60, 8), set(0, 8)) == nil)
        #expect(result(set(60, nil), set(60, 8)) == nil)
        #expect(result(set(60, 8), set(60, nil)) == nil)
        #expect(result(set(nil, 8), set(60, 8)) == nil)
        #expect(result(set(60, 8, type: .warmUp), set(60, 8)) == nil)
    }
}
