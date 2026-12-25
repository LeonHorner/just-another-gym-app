import Foundation

/// The plates to load for a weight.
public struct PlateBreakdown: Sendable, Equatable {
    /// Identical plates.
    public struct Stack: Sendable, Equatable {
        public var weight: Double
        public var count: Int

        public init(weight: Double, count: Int) {
            self.weight = weight
            self.count = count
        }
    }

    public var loading: PlateLoading
    /// Plates per side or in total, depending on `loading`, heaviest first.
    public var plates: [Stack]
    /// The weight to reach, as it is logged.
    public var targetWeight: Double
    /// The weight of the base and `plates`, as it is logged. The nearest possible one if not `isExact`.
    public var achievableWeight: Double

    /// Smaller differences only come from rounding a weight to the shown decimals of the other unit.
    public var isExact: Bool {
        abs(difference) <= 0.025
    }

    /// Positive when the plates weigh more than the target.
    public var difference: Double {
        achievableWeight - targetWeight
    }
}

extension Variant {
    /// Whether plates are calculated. Assisted and body weight variants have none to load.
    public var usesPlateCalculator: Bool {
        plateLoading != nil && (weightKind == .absolute || weightKind == .added)
    }

    /// The plates of `plateSet` for a logged weight. Total weights include the base weight, added ones do not.
    public func plateBreakdown(forLoggedWeight loggedWeight: Double?, plateSet: PlateSet)
        -> PlateBreakdown?
    {
        guard usesPlateCalculator, let loading = plateLoading, let loggedWeight,
            loggedWeight.isFinite
        else {
            return nil
        }
        let base = weightKind == .absolute ? baseWeight ?? 0 : 0
        let sides = loading == .perSide ? 2 : 1
        let stacks = PlateCalculator.plates(
            for: max(0, loggedWeight - base) / Double(sides),
            from: plateSet.plates.map {
                Plate(weight: $0.weight, count: $0.count.map { $0 / sides })
            }
        )
        let loaded = stacks.reduce(0) { $0 + $1.weight * Double($1.count) }
        return PlateBreakdown(
            loading: loading,
            plates: stacks,
            targetWeight: loggedWeight,
            achievableWeight: WeightMath.normalized(base + loaded * Double(sides))
        )
    }
}

/// Finds plates for a weight. Of all combinations nearest to it, it takes the one with the heaviest plates.
enum PlateCalculator {
    /// Above this, the heaviest plates are loaded without a search, so that a typing mistake costs no time.
    private static let searchedKilograms = 500.0
    private static let maximumSteps = 200_000

    /// - Parameter plates: Available plates for one side, heaviest first.
    static func plates(for target: Double, from plates: [Plate]) -> [PlateBreakdown.Stack] {
        var counts = [Int](repeating: 0, count: plates.count)
        var remaining = target
        for (index, plate) in plates.enumerated() where remaining > searchedKilograms {
            let needed = Int(((remaining - searchedKilograms) / plate.weight).rounded(.up))
            counts[index] = min(needed, plate.count ?? needed)
            remaining -= Double(counts[index]) * plate.weight
        }

        let left = zip(plates, counts).map { plate, used in
            Plate(weight: plate.weight, count: plate.count.map { $0 - used })
        }
        for (index, count) in search(for: max(0, remaining), from: left).enumerated() {
            counts[index] += count
        }
        return zip(plates, counts).filter { $1 > 0 }.map {
            PlateBreakdown.Stack(weight: $0.weight, count: $1)
        }
    }

    private static func search(for target: Double, from plates: [Plate]) -> [Int] {
        guard let heaviest = plates.first else { return [] }
        // Whole numbers avoid rounding errors: thousandths of a pound, or grams.
        let isPounds = plates.allSatisfy { WeightUnit.entryUnit(ofKilograms: $0.weight) == .lb }
        let scale = 1000 / (isPounds ? WeightUnit.kilogramsPerPound : 1)
        let amounts = plates.map { Int(($0.weight * scale).rounded()) }
        // One more plate than needed can be nearer than one less.
        let limit = Int((target + heaviest.weight) * scale)
        let step = max(
            amounts.reduce(0, greatestCommonDivisor),
            (limit + maximumSteps - 1) / maximumSteps,
            1
        )
        let sizes = amounts.map { Int((Double($0) / Double(step)).rounded()) }

        // reachable[index] tells which sums the plates from `index` on can form.
        var reachable = [[Bool]](repeating: [], count: plates.count + 1)
        reachable[plates.count] = [Bool](repeating: false, count: limit / step + 1)
        reachable[plates.count][0] = true
        for index in plates.indices.reversed() {
            reachable[index] = sums(
                adding: sizes[index],
                count: plates[index].count,
                to: reachable[index + 1]
            )
        }

        let targetSum = target * scale / Double(step)
        var sum = 0
        for candidate in reachable[0].indices where reachable[0][candidate] {
            // The small margin keeps the lower sum when both are equally near.
            if abs(Double(candidate) - targetSum) < abs(Double(sum) - targetSum) - 1e-6 {
                sum = candidate
            }
        }

        return plates.indices.map { index in
            guard sizes[index] > 0 else { return 0 }
            var count = min(sum / sizes[index], plates[index].count ?? .max)
            while !reachable[index + 1][sum - count * sizes[index]] { count -= 1 }
            sum -= count * sizes[index]
            return count
        }
    }

    private static func sums(adding size: Int, count: Int?, to sums: [Bool]) -> [Bool] {
        guard size > 0 else { return sums }
        var result = sums
        /// How many of these plates each sum needs at least.
        var used = [Int](repeating: 0, count: sums.count)
        for sum in sums.indices.dropFirst(size) where !result[sum] && result[sum - size] {
            guard used[sum - size] < count ?? .max else { continue }
            result[sum] = true
            used[sum] = used[sum - size] + 1
        }
        return result
    }

    private static func greatestCommonDivisor(_ lhs: Int, _ rhs: Int) -> Int {
        rhs == 0 ? lhs : greatestCommonDivisor(rhs, lhs % rhs)
    }
}
