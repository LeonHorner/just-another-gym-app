import Foundation

/// Unit in which weights are shown and entered. Stored weights are always in kilograms.
public enum WeightUnit: String, Codable, Sendable, CaseIterable, Equatable {
    case kg
    case lb
}

/// How load is interpreted for a variant.
public enum WeightKind: String, Codable, Sendable, CaseIterable, Equatable {
    /// External load (machine stack, barbell, dumbbell).
    case absolute
    /// Body weight plus external load (e.g., weighted dips or pull-ups).
    case added
    /// Body weight minus machine assistance (less assistance = heavier load).
    case assisted
    /// Body weight only without external load.
    case bodyweight
}

/// Deterministic floating-point-safe arithmetic for weights, steps, and discrete stacks.
public enum WeightMath {
    /// Tolerance used when comparing weights to avoid binary float artifacts.
    public static let epsilon: Double = 1e-6

    /// Returns whether two weights are equal within `epsilon`.
    public static func areEqual(_ lhs: Double, _ rhs: Double) -> Bool {
        abs(lhs - rhs) <= epsilon
    }

    /// Whether `weight` is less **load** than `other` (for `.assisted`, more assistance).
    public static func isLighterLoad(
        _ weight: Double,
        than other: Double,
        kind: WeightKind
    ) -> Bool {
        kind == .assisted ? weight > other + epsilon : weight < other - epsilon
    }

    /// Cleans tiny IEEE-754 representation noise (e.g. `57.50000000000001` -> `57.5`).
    public static func normalized(_ value: Double) -> Double {
        // Ten decimals keep the exact equivalent of weights in pounds.
        let scale = 10_000_000_000.0
        let rounded = (value * scale).rounded() / scale
        return rounded == -0.0 ? 0.0 : rounded
    }

    /// Whether an entered weight is so far above `reference` that it is probably a typing mistake.
    /// Without a reference only weights above 500 are.
    public static func isUnusuallyHigh(_ weight: Double, comparedTo reference: Double?) -> Bool {
        guard let reference, reference > 0 else { return weight > 500 }
        return weight > reference * 2 && weight > reference + 20
    }

    /// Computes one progression step up in **load** (for `.assisted`, lowers assistance).
    public static func nextLoadWeight(
        from current: Double,
        kind: WeightKind,
        step: Double?,
        availableWeights: [Double]?
    ) -> Double? {
        guard kind != .bodyweight else { return nil }
        if kind == .assisted {
            return shiftDown(from: current, step: step, availableWeights: availableWeights)
        }
        return shiftUp(from: current, step: step, availableWeights: availableWeights)
    }

    /// Computes one progression step down in **load** (for `.assisted`, increases assistance).
    public static func previousLoadWeight(
        from current: Double,
        kind: WeightKind,
        step: Double?,
        availableWeights: [Double]?
    ) -> Double? {
        guard kind != .bodyweight else { return nil }
        if kind == .assisted {
            return shiftUp(from: current, step: step, availableWeights: availableWeights)
        }
        return shiftDown(from: current, step: step, availableWeights: availableWeights)
    }

    /// Rounds `target` to the nearest allowed weight; exact ties round down.
    public static func roundToNearest(
        target: Double,
        step: Double?,
        availableWeights: [Double]?
    ) -> Double? {
        if let weights = sortedUnique(availableWeights), !weights.isEmpty {
            return nearestEntry(to: target, in: weights)
        }
        guard let step, step > 0 else {
            return max(0, normalized(target))
        }
        let ratio = target / step
        // Subtract a tiny epsilon before flooring (ratio + 0.5) so exact halves round down.
        let units = floor(ratio + 0.5 - 1e-9)
        return max(0, normalized(units * step))
    }

    /// Returns sorted unique non-negative available weights, if provided.
    public static func sortedUnique(_ availableWeights: [Double]?) -> [Double]? {
        guard let availableWeights, !availableWeights.isEmpty else { return nil }
        let sorted = availableWeights.filter { $0 >= 0 && $0.isFinite }.sorted()
        var unique: [Double] = []
        unique.reserveCapacity(sorted.count)
        for value in sorted {
            if let last = unique.last, areEqual(last, value) {
                continue
            }
            unique.append(normalized(value))
        }
        return unique.isEmpty ? nil : unique
    }

    private static func shiftUp(
        from current: Double,
        step: Double?,
        availableWeights: [Double]?
    ) -> Double {
        if let weights = sortedUnique(availableWeights) {
            if let next = weights.first(where: { $0 > current + epsilon }) {
                return next
            }
            return weights.last ?? normalized(current)
        }
        if let step, step > 0 {
            return normalized(current + step)
        }
        return normalized(current)
    }

    private static func shiftDown(
        from current: Double,
        step: Double?,
        availableWeights: [Double]?
    ) -> Double {
        if let weights = sortedUnique(availableWeights) {
            if let prev = weights.last(where: { $0 < current - epsilon }) {
                return prev
            }
            return weights.first ?? max(0, normalized(current))
        }
        if let step, step > 0 {
            return max(0, normalized(current - step))
        }
        return max(0, normalized(current))
    }

    private static func nearestEntry(to target: Double, in sorted: [Double]) -> Double {
        guard var best = sorted.first else { return max(0, normalized(target)) }
        var bestDistance = abs(best - target)
        for candidate in sorted.dropFirst() {
            let distance = abs(candidate - target)
            // Strict '<' keeps the lower candidate on exact ties because `sorted` is ascending.
            if distance + epsilon < bestDistance {
                best = candidate
                bestDistance = distance
            }
        }
        return best
    }
}
