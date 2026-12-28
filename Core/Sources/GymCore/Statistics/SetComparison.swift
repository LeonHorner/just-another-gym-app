/// A working set compared with the same set of the previous session.
public struct SetComparison: Sendable, Equatable {
    public enum Result: Sendable, Equatable {
        case better
        /// As many repetitions as match the previous set, to the nearest whole number.
        case equal
        case lower
    }

    public var result: Result
    /// Change of the estimated 10RM in kilograms, or `nil` if the exercise has none.
    public var tenRMDifference: Double?
    public var repsDifference: Int

    public init(result: Result, tenRMDifference: Double?, repsDifference: Int) {
        self.result = result
        self.tenRMDifference = tenRMDifference
        self.repsDifference = repsDifference
    }
}

extension StatisticsEngine {
    /// Estimated weight for ten repetitions, from the same formula as `estimated1RM`. Only a working set with an
    /// absolute weight has one: added weight and assistance say nothing about the whole load without the body weight.
    public static func estimated10RM(of set: WorkoutSet, kind: WeightKind) -> Double? {
        guard kind == .absolute, set.type == .working else { return nil }
        let oneRM = estimated1RM(weight: set.weight ?? 0, reps: set.reps ?? 0)
        guard oneRM > 0 else { return nil }
        return WeightMath.normalized(oneRM / (1.0 + 10 / 30.0))
    }

    /// Repetitions at `newWeight` that match `reps` repetitions at `weight` by the estimated 1RM, to the nearest whole
    /// number. 0 if already a single repetition would be more.
    public static func equivalentReps(weight: Double, reps: Int, newWeight: Double) -> Int? {
        let oneRM = estimated1RM(weight: weight, reps: reps)
        guard oneRM > 0, newWeight > 0 else { return nil }
        let exact = 30.0 * (oneRM / newWeight - 1.0)
        // The formula treats a single repetition as the 1RM itself, so it stands at 0 instead of 1.
        if exact < 1.0 - WeightMath.epsilon { return exact < -0.5 ? 0 : 1 }
        // Keeps the number in the range of `Int` for a tiny new weight.
        let rounded = min((exact + 0.5 + WeightMath.epsilon).rounded(.down), 1_000)
        return max(2, Int(rounded))
    }

    /// Compares a working set with the same set of the previous session. `nil` if a value is missing or the weights
    /// cannot be compared.
    public static func compareSets(
        _ set: WorkoutSet,
        previous: WorkoutSet,
        kind: WeightKind
    ) -> SetComparison? {
        guard set.type == .working, previous.type == .working,
            let reps = set.reps, reps > 0,
            let previousReps = previous.reps, previousReps > 0,
            let matching = matchingReps(for: set, previous: previous, kind: kind)
        else { return nil }
        let tenRM = estimated10RM(of: set, kind: kind)
        let previousTenRM = estimated10RM(of: previous, kind: kind)
        let difference: Double? =
            if let tenRM, let previousTenRM {
                WeightMath.normalized(tenRM - previousTenRM)
            } else {
                nil
            }
        return SetComparison(
            result: reps > matching ? .better : (reps == matching ? .equal : .lower),
            tenRMDifference: difference,
            repsDifference: reps - previousReps
        )
    }

    /// Repetitions that `set` needs at its weight to match `previous`.
    private static func matchingReps(
        for set: WorkoutSet,
        previous: WorkoutSet,
        kind: WeightKind
    ) -> Int? {
        guard let previousReps = previous.reps else { return nil }
        if kind == .bodyweight { return previousReps }
        guard let weight = set.weight, let previousWeight = previous.weight else { return nil }
        if WeightMath.areEqual(weight, previousWeight) { return previousReps }
        guard kind == .absolute else { return nil }
        return equivalentReps(weight: previousWeight, reps: previousReps, newWeight: weight)
    }
}
