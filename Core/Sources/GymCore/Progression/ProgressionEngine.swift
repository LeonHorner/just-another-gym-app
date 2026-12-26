import Foundation

/// High-level recommendation for the next session's working weight.
public enum ProgressionAction: String, Codable, Sendable, Equatable {
    case none
    case increase
    case hold
    case decrease
}

/// Typed, localizable explanation of why a progression suggestion was produced.
public enum ProgressionRationale: Codable, Sendable, Equatable {
    case noHistory
    case allWorkingSetsReachedMax
    case holdAndAddRep
    case firstSetBelowMin
    case stagnationDetected(sessionsWithoutProgress: Int)
    case inSessionReduction(repMin: Int)
}

/// Deterministic suggestion computed purely from the history of a single variant.
public struct ProgressionSuggestion: Sendable, Equatable {
    public var action: ProgressionAction
    public var workingWeight: Double?
    public var targetReps: [Int]?
    public var isStagnating: Bool
    public var resetWeight: Double?
    public var rationale: ProgressionRationale

    public init(
        action: ProgressionAction,
        workingWeight: Double? = nil,
        targetReps: [Int]? = nil,
        isStagnating: Bool = false,
        resetWeight: Double? = nil,
        rationale: ProgressionRationale
    ) {
        self.action = action
        self.workingWeight = workingWeight
        self.targetReps = targetReps
        self.isStagnating = isStagnating
        self.resetWeight = resetWeight
        self.rationale = rationale
    }
}

/// Derived warm-up set values.
public struct WarmUpSuggestion: Sendable, Equatable {
    public var weight: Double
    public var reps: Int

    public init(weight: Double, reps: Int) {
        self.weight = weight
        self.reps = reps
    }
}

/// Implements the normative double-progression rules documented in `docs/requirements.md`
/// and verified against `spec/progression/cases.json`.
public enum ProgressionEngine {
    /// Minimum number of consecutive sessions without progress to trigger a stagnation flag.
    public static let stagnationSessionCount = 3

    /// Computes the suggested weight and per-set repetition targets for the next session.
    /// - Parameter history: Logged sessions of the **same variant**, ordered oldest first.
    public static func suggestNextSession(
        variant: Variant,
        repRange: RepRange,
        plannedSets: Int,
        history: [[WorkoutSet]]
    ) -> ProgressionSuggestion {
        let workingSessions: [[WorkoutSet]] = history.compactMap { session in
            let working = session.filter { $0.type == .working }
            return working.isEmpty ? nil : working
        }

        // Rule 7: no history -> no suggestion.
        guard let lastWorkingSets = workingSessions.last else {
            return ProgressionSuggestion(
                action: .none,
                workingWeight: nil,
                targetReps: nil,
                isStagnating: false,
                resetWeight: nil,
                rationale: .noHistory
            )
        }

        // Rule 1: working weight is the first working set; warm-ups are ignored.
        let firstSet = lastWorkingSets[0]
        let lastWorkingWeight = firstSet.weight
        let firstReps = firstSet.reps ?? repRange.min

        let isStagnating = detectStagnation(in: workingSessions)
        let resetWeight: Double? =
            isStagnating
            ? computeResetWeight(from: lastWorkingWeight, variant: variant)
            : nil

        // Rule 5: first working set below lower bound -> start one load step lower next session.
        if firstReps < repRange.min {
            let decreasedWeight = lastWorkingWeight.flatMap {
                WeightMath.previousLoadWeight(
                    from: $0,
                    kind: variant.weightKind,
                    step: variant.weightStep,
                    availableWeights: variant.availableWeights
                )
            }
            return ProgressionSuggestion(
                action: .decrease,
                workingWeight: decreasedWeight,
                targetReps: Array(repeating: repRange.min, count: max(0, plannedSets)),
                isStagnating: isStagnating,
                resetWeight: resetWeight,
                rationale: isStagnating
                    ? .stagnationDetected(sessionsWithoutProgress: stagnationSessionCount)
                    : .firstSetBelowMin
            )
        }

        // Rule 2: all working sets at the working weight and at/above the upper bound -> increase load.
        let allAtWorkingWeight = lastWorkingSets.allSatisfy { set in
            switch (set.weight, lastWorkingWeight) {
            case let (setWeight?, base?):
                return WeightMath.areEqual(setWeight, base)
            case (nil, nil):
                return variant.weightKind == .bodyweight
            default:
                return false
            }
        }
        let allAtMaxReps = lastWorkingSets.allSatisfy { ($0.reps ?? 0) >= repRange.max }

        if allAtWorkingWeight && allAtMaxReps {
            let increasedWeight = lastWorkingWeight.flatMap {
                WeightMath.nextLoadWeight(
                    from: $0,
                    kind: variant.weightKind,
                    step: variant.weightStep,
                    availableWeights: variant.availableWeights
                )
            }
            return ProgressionSuggestion(
                action: .increase,
                workingWeight: increasedWeight,
                targetReps: Array(repeating: repRange.min, count: max(0, plannedSets)),
                isStagnating: false,
                resetWeight: nil,
                rationale: .allWorkingSetsReachedMax
            )
        }

        // Rule 3: otherwise keep working weight and add +1 rep per set (capped at max).
        let targetReps: [Int] = (0..<max(0, plannedSets)).map { index in
            guard index < lastWorkingSets.count, let previousReps = lastWorkingSets[index].reps
            else {
                return repRange.min
            }
            return min(previousReps + 1, repRange.max)
        }

        return ProgressionSuggestion(
            action: .hold,
            workingWeight: lastWorkingWeight.map(WeightMath.normalized),
            targetReps: targetReps,
            isStagnating: isStagnating,
            resetWeight: resetWeight,
            rationale: isStagnating
                ? .stagnationDetected(sessionsWithoutProgress: stagnationSessionCount)
                : .holdAndAddRep
        )
    }

    /// Rule 4: if any working set in the current session fell below `repRange.min`, suggests one step
    /// less load for the remaining sets of the same session. Returns `nil` when no reduction applies.
    public static func suggestNextSetWeight(
        variant: Variant,
        repRange: RepRange,
        currentSessionSets: [WorkoutSet]
    ) -> Double? {
        guard variant.weightKind != .bodyweight else { return nil }
        let workingSets = currentSessionSets.filter { $0.type == .working }
        guard
            let triggeredSet = workingSets.last(where: { ($0.reps ?? repRange.min) < repRange.min }
            ),
            let triggeredWeight = triggeredSet.weight
        else {
            return nil
        }

        return WeightMath.previousLoadWeight(
            from: triggeredWeight,
            kind: variant.weightKind,
            step: variant.weightStep,
            availableWeights: variant.availableWeights
        )
    }

    /// Rule 6 helper: returns `true` when the last three sessions share the same working weight
    /// and neither the second nor third session beat the first on any working set.
    public static func detectStagnation(in workingSessions: [[WorkoutSet]]) -> Bool {
        guard workingSessions.count >= stagnationSessionCount else { return false }
        let window = Array(workingSessions.suffix(stagnationSessionCount))
        let firstWeight = window[0][0].weight

        let sameWeight = window.allSatisfy { session in
            let sessionWeight = session[0].weight
            switch (firstWeight, sessionWeight) {
            case let (lhs?, rhs?):
                return WeightMath.areEqual(lhs, rhs)
            case (nil, nil):
                return true
            default:
                return false
            }
        }
        guard sameWeight else { return false }

        let baseline = window[0]
        for later in window.dropFirst() {
            for (index, set) in later.enumerated() where index < baseline.count {
                let laterReps = set.reps ?? 0
                let baseReps = baseline[index].reps ?? 0
                if laterReps > baseReps {
                    return false
                }
            }
        }
        return true
    }

    /// Computes a reset load (~90 % for absolute/added, ~110 % assistance for assisted), rounded with ties down
    /// and at least one step lighter than the working weight. Returns `nil` if there is no lighter load.
    public static func computeResetWeight(from workingWeight: Double?, variant: Variant) -> Double?
    {
        guard variant.weightKind != .bodyweight, let workingWeight else { return nil }
        let factor = variant.weightKind == .assisted ? 1.1 : 0.9
        let rounded = WeightMath.roundToNearest(
            target: workingWeight * factor,
            step: variant.weightStep,
            availableWeights: variant.availableWeights
        )
        let oneStepLighter = WeightMath.previousLoadWeight(
            from: workingWeight,
            kind: variant.weightKind,
            step: variant.weightStep,
            availableWeights: variant.availableWeights
        )
        return [rounded, oneStepLighter]
            .compactMap { $0 }
            .first { isUsableReset($0, from: workingWeight, kind: variant.weightKind) }
    }

    private static func isUsableReset(
        _ weight: Double,
        from workingWeight: Double,
        kind: WeightKind
    ) -> Bool {
        if kind == .assisted { return weight > workingWeight + WeightMath.epsilon }
        // Without any weight an absolute exercise has no load left.
        if kind == .absolute && weight <= WeightMath.epsilon { return false }
        return weight < workingWeight - WeightMath.epsilon
    }

    /// Derives one suggested warm-up set from the working weight (first: 60 % × 8, subsequent: 75 % × 5).
    public static func suggestWarmUpSet(
        workingWeight: Double,
        variant: Variant,
        existingWarmUpCount: Int
    ) -> WarmUpSuggestion {
        let ratio = existingWarmUpCount == 0 ? 0.6 : 0.75
        let reps = existingWarmUpCount == 0 ? 8 : 5
        let rounded =
            WeightMath.roundToNearest(
                target: workingWeight * ratio,
                step: variant.weightStep,
                availableWeights: variant.availableWeights
            ) ?? WeightMath.normalized(workingWeight * ratio)
        return WarmUpSuggestion(weight: rounded, reps: reps)
    }

    /// Rest after a warm-up set: at most one minute, and never longer than the rest of the exercise.
    public static func restSecondsAfterWarmUp(exerciseRestSeconds: Int) -> Int {
        min(60, exerciseRestSeconds)
    }
}
