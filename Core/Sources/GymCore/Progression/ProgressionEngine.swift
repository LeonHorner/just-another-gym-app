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
    case laterSetWasBetter
    case holdAndAddRep
    case firstSetBelowMin
    case stagnationDetected(sessionsWithoutProgress: Int)
    case afterBreak(weeks: Int)
    case inSessionReduction(repMin: Int)
}

/// Choices of the user for the suggestions.
public struct ProgressionOptions: Sendable, Equatable {
    /// Rule 9: start with the weight of a later set that was heavier and better than the first.
    public var startsAtBestSet: Bool

    public init(startsAtBestSet: Bool = true) {
        self.startsAtBestSet = startsAtBestSet
    }
}

/// Planned weight and repetitions of one working set.
public struct SetTarget: Sendable, Equatable {
    public var weight: Double?
    public var reps: Int?

    public init(weight: Double?, reps: Int?) {
        self.weight = weight
        self.reps = reps
    }
}

/// Deterministic suggestion computed purely from the history of a single variant.
public struct ProgressionSuggestion: Sendable, Equatable {
    public var action: ProgressionAction
    public var workingWeight: Double?
    public var targetReps: [Int]?
    /// Weight per set if a set does not use `workingWeight`, otherwise `nil`.
    public var targetWeights: [Double]?
    public var isStagnating: Bool
    public var resetWeight: Double?
    /// Repetitions per set for a reset at the same weight, instead of `resetWeight`.
    public var resetReps: [Int]?
    public var rationale: ProgressionRationale

    public init(
        action: ProgressionAction,
        workingWeight: Double? = nil,
        targetReps: [Int]? = nil,
        targetWeights: [Double]? = nil,
        isStagnating: Bool = false,
        resetWeight: Double? = nil,
        resetReps: [Int]? = nil,
        rationale: ProgressionRationale
    ) {
        self.action = action
        self.workingWeight = workingWeight
        self.targetReps = targetReps
        self.targetWeights = targetWeights
        self.isStagnating = isStagnating
        self.resetWeight = resetWeight
        self.resetReps = resetReps
        self.rationale = rationale
    }

    /// Suggested weight of the working set at `index`.
    public func weight(ofSet index: Int) -> Double? {
        guard let targetWeights, targetWeights.indices.contains(index) else { return workingWeight }
        return targetWeights[index]
    }
}

/// Sessions without progress and the kind of reset they suggest.
public struct Stagnation: Sendable, Equatable {
    /// Repetitions per set of the last session for a reset at the same weight; `nil` if the weight is to be reset.
    public var resetReps: [Int]?

    public init(resetReps: [Int]?) {
        self.resetReps = resetReps
    }

    /// `resetReps` for each set of the next session. Sets the last one did not have start low.
    public func plannedResetReps(plannedSets: Int, repRange: RepRange) -> [Int]? {
        resetReps.map { reps in
            (0..<max(0, plannedSets)).map { $0 < reps.count ? reps[$0] : repRange.min }
        }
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
    /// - Parameter trainingBreak: Time since the exercise was last done; `nil` ignores breaks.
    public static func suggestNextSession(
        variant: Variant,
        repRange: RepRange,
        plannedSets: Int,
        history: [[WorkoutSet]],
        trainingBreak: TrainingBreak? = nil,
        options: ProgressionOptions = ProgressionOptions()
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

        if let trainingBreak, trainingBreak.pausesProgress {
            return suggestAfterBreak(
                variant: variant,
                repRange: repRange,
                plannedSets: plannedSets,
                lastWorkingSets: lastWorkingSets,
                trainingBreak: trainingBreak
            )
        }

        // Rule 9: a later set was heavier and better than the first -> start with its weight.
        if options.startsAtBestSet,
            let best = betterLaterSetIndex(
                in: lastWorkingSets,
                kind: variant.weightKind,
                repRange: repRange
            )
        {
            let weight = lastWorkingSets[best].weight.map(WeightMath.normalized)
            return ProgressionSuggestion(
                action: .increase,
                workingWeight: weight,
                targetReps: (0..<max(0, plannedSets)).map { index in
                    matchingReps(
                        for: index < lastWorkingSets.count
                            ? lastWorkingSets[max(index, best)] : nil,
                        at: weight,
                        kind: variant.weightKind,
                        in: repRange
                    )
                },
                rationale: .laterSetWasBetter
            )
        }

        let stagnation = detectStagnation(
            in: workingSessions,
            kind: variant.weightKind,
            repRange: repRange
        )
        let isStagnating = stagnation != nil
        let resetReps = stagnation?.plannedResetReps(plannedSets: plannedSets, repRange: repRange)
        let resetWeight: Double? =
            isStagnating && resetReps == nil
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
            let targets = continuedTargets(
                after: lastWorkingSets,
                workingWeight: decreasedWeight,
                isDecreased: true,
                plannedSets: plannedSets,
                variant: variant,
                repRange: repRange
            )
            return ProgressionSuggestion(
                action: .decrease,
                workingWeight: decreasedWeight,
                targetReps: targets.reps,
                targetWeights: targets.weights,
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
                targetReps: (0..<max(0, plannedSets)).map { index in
                    matchingReps(
                        for: index < lastWorkingSets.count ? lastWorkingSets[index] : nil,
                        at: increasedWeight,
                        kind: variant.weightKind,
                        in: repRange
                    )
                },
                isStagnating: false,
                resetWeight: nil,
                rationale: .allWorkingSetsReachedMax
            )
        }

        // Rule 3: otherwise keep the weights and add +1 rep per set (capped at max).
        let workingWeight = lastWorkingWeight.map(WeightMath.normalized)
        let targets = continuedTargets(
            after: lastWorkingSets,
            workingWeight: workingWeight,
            plannedSets: plannedSets,
            variant: variant,
            repRange: repRange
        )

        return ProgressionSuggestion(
            action: .hold,
            workingWeight: workingWeight,
            targetReps: targets.reps,
            targetWeights: targets.weights,
            isStagnating: isStagnating,
            resetWeight: resetWeight,
            resetReps: resetReps,
            rationale: isStagnating
                ? .stagnationDetected(sessionsWithoutProgress: stagnationSessionCount)
                : .holdAndAddRep
        )
    }

    /// Targets of the next session at `workingWeight` or, for a set that was lighter, at its own weight. A lighter set at
    /// the upper end of `repRange` moves up one step until it has caught up. Repetitions stay within the range.
    /// - Parameter isDecreased: `workingWeight` is less than in the last session, so heavier sets start low.
    /// - Parameter repeatsLast: Neither adds repetitions nor moves a lighter set up.
    private static func continuedTargets(
        after lastSets: [WorkoutSet],
        workingWeight: Double?,
        isDecreased: Bool = false,
        repeatsLast: Bool = false,
        plannedSets: Int,
        variant: Variant,
        repRange: RepRange
    ) -> (reps: [Int], weights: [Double]?) {
        let kind = variant.weightKind
        var targets: [SetTarget] = []
        for index in 0..<max(0, plannedSets) {
            guard index < lastSets.count else {
                let weight = targets.last?.weight ?? workingWeight
                targets.append(SetTarget(weight: weight, reps: repRange.min))
                continue
            }
            let last = lastSets[index]
            var target = SetTarget(weight: workingWeight, reps: repRange.min)
            var continues = !isDecreased
            if let workingWeight, let lastWeight = last.weight {
                continues =
                    continues
                    || !WeightMath.isLighterLoad(workingWeight, than: lastWeight, kind: kind)
                if WeightMath.isLighterLoad(lastWeight, than: workingWeight, kind: kind) {
                    target.weight = WeightMath.normalized(lastWeight)
                }
            }
            if continues, let lastReps = last.reps {
                let reps = repeatsLast ? lastReps : lastReps + 1
                target.reps = max(repRange.min, min(reps, repRange.max))
            }
            if !repeatsLast, (last.reps ?? 0) >= repRange.max,
                let workingWeight, let weight = target.weight,
                WeightMath.isLighterLoad(weight, than: workingWeight, kind: kind),
                let next = WeightMath.nextLoadWeight(
                    from: weight,
                    kind: kind,
                    step: variant.weightStep,
                    availableWeights: variant.availableWeights
                ),
                WeightMath.isLighterLoad(weight, than: next, kind: kind)
            {
                let raised =
                    WeightMath.isLighterLoad(next, than: workingWeight, kind: kind)
                    ? next : workingWeight
                target = SetTarget(
                    weight: raised,
                    reps: matchingReps(for: last, at: raised, kind: kind, in: repRange)
                )
            }
            targets.append(target)
        }
        let weights = targets.compactMap(\.weight)
        let differs =
            workingWeight.map { working in
                weights.contains { !WeightMath.areEqual($0, working) }
            } ?? false
        return (targets.map { $0.reps ?? repRange.min }, differs ? weights : nil)
    }

    /// Rule 9: position of the best set after the first of `workingSets` that was heavier, reached the lower end of
    /// `repRange` and has a clearly higher estimated 10RM. `nil` without one, and for weights that say nothing about
    /// the whole load.
    public static func betterLaterSetIndex(
        in workingSets: [WorkoutSet],
        kind: WeightKind,
        repRange: RepRange
    ) -> Int? {
        guard kind == .absolute, let first = workingSets.first, let firstWeight = first.weight
        else { return nil }
        var best: (index: Int, tenRM: Double)?
        for (index, set) in workingSets.enumerated() {
            guard let weight = set.weight, weight > firstWeight + WeightMath.epsilon,
                (set.reps ?? 0) >= repRange.min,
                StatisticsEngine.compareSets(set, previous: first, kind: kind)?.result == .better,
                let tenRM = StatisticsEngine.estimated10RM(of: set, kind: kind),
                tenRM > best?.tenRM ?? 0
            else { continue }
            best = (index, tenRM)
        }
        return best?.index
    }

    /// Repetitions at the increased `weight` that match the estimated 10RM of `lastSet`, within `repRange`. The lower end
    /// if there is nothing to compare: an additional planned set, or an exercise whose load depends on the body weight.
    private static func matchingReps(
        for lastSet: WorkoutSet?,
        at weight: Double?,
        kind: WeightKind,
        in repRange: RepRange
    ) -> Int {
        guard kind == .absolute, let weight, let lastWeight = lastSet?.weight,
            let lastReps = lastSet?.reps,
            let reps = StatisticsEngine.equivalentReps(
                weight: lastWeight,
                reps: lastReps,
                newWeight: weight
            )
        else { return repRange.min }
        return max(repRange.min, min(reps, repRange.max))
    }

    /// Rule 8: after a break the last session is repeated without an increase. Only rule 5 still lowers the weight.
    /// After a longer one a lighter weight is suggested as a reset.
    private static func suggestAfterBreak(
        variant: Variant,
        repRange: RepRange,
        plannedSets: Int,
        lastWorkingSets: [WorkoutSet],
        trainingBreak: TrainingBreak
    ) -> ProgressionSuggestion {
        let lastWeight = lastWorkingSets[0].weight
        let isBelowMin = (lastWorkingSets[0].reps ?? repRange.min) < repRange.min
        var workingWeight = lastWeight.map(WeightMath.normalized)
        if isBelowMin, let lastWeight,
            let lowered = WeightMath.previousLoadWeight(
                from: lastWeight,
                kind: variant.weightKind,
                step: variant.weightStep,
                availableWeights: variant.availableWeights
            )
        {
            workingWeight = lowered
        }
        var resetWeight: Double?
        if let reduction = trainingBreak.weightReduction, let workingWeight,
            let lighter = computeResetWeight(
                from: lastWeight,
                variant: variant,
                reduction: reduction
            ),
            isUsableReset(lighter, from: workingWeight, kind: variant.weightKind)
        {
            resetWeight = lighter
        }
        let targets = continuedTargets(
            after: lastWorkingSets,
            workingWeight: workingWeight,
            isDecreased: isBelowMin,
            repeatsLast: true,
            plannedSets: plannedSets,
            variant: variant,
            repRange: repRange
        )
        return ProgressionSuggestion(
            action: isBelowMin ? .decrease : .hold,
            workingWeight: workingWeight,
            targetReps: targets.reps,
            targetWeights: targets.weights,
            resetWeight: resetWeight,
            rationale: .afterBreak(weeks: trainingBreak.exerciseWeeks)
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

    /// Rule 4 for the open sets: the weight of `suggestNextSetWeight` and at least the lower end of `repRange`. A set
    /// that was planned lighter keeps its weight. Returns `nil` when no reduction applies.
    /// - Parameter plannedSets: The open working sets as they were planned without a reduction.
    public static func suggestRemainingSets(
        variant: Variant,
        repRange: RepRange,
        currentSessionSets: [WorkoutSet],
        plannedSets: [SetTarget]
    ) -> [SetTarget]? {
        guard
            let reduced = suggestNextSetWeight(
                variant: variant,
                repRange: repRange,
                currentSessionSets: currentSessionSets
            )
        else { return nil }
        return plannedSets.map { planned in
            SetTarget(
                weight: lighterLoad(planned.weight, reduced, kind: variant.weightKind),
                reps: max(planned.reps ?? repRange.min, repRange.min)
            )
        }
    }

    /// The planned weight of a set if it is already lighter than `reduced`, otherwise `reduced`. Keeps a reduction or a
    /// reset from raising a set.
    public static func lighterLoad(
        _ planned: Double?,
        _ reduced: Double,
        kind: WeightKind
    ) -> Double {
        guard let planned, WeightMath.isLighterLoad(planned, than: reduced, kind: kind) else {
            return reduced
        }
        return planned
    }

    /// Rule 6: the last three sessions share the same working weight and neither the second nor the third session beat
    /// the first on any working set, by repetitions or by load within `repRange`. A repetition reset starts the count again, and a session that leads to an
    /// increase never stagnates. Without `repRange` only a weight reset is possible.
    /// - Parameter workingSessions: Working sets per session, oldest first, without empty sessions.
    public static func detectStagnation(
        in workingSessions: [[WorkoutSet]],
        kind: WeightKind,
        repRange: RepRange?
    ) -> Stagnation? {
        var start = 0
        var hadRepetitionReset = false
        var stagnation: Stagnation?
        let beatsAnySet = { (session: [WorkoutSet], baseline: [WorkoutSet]) in
            zip(session, baseline).contains {
                beats($0, $1, kind: kind, minReps: repRange?.min ?? 1)
            }
        }
        for (index, session) in workingSessions.enumerated() {
            let previous = index > 0 ? workingSessions[index - 1] : nil
            if let previous, hasSameWeight(previous[0], session[0]) {
                if stagnation?.resetReps != nil, !beatsAnySet(session, previous),
                    dropsRepetitions(session, after: previous)
                {
                    start = index
                    hadRepetitionReset = true
                }
            } else {
                start = index
                hadRepetitionReset = false
            }
            let window = Array(workingSessions[start...index].suffix(stagnationSessionCount))
            let leadsToIncrease = repRange.map { isAtUpperEnd(session, of: $0) } ?? false
            let isFlat =
                window.count >= stagnationSessionCount
                && !window.dropFirst().contains { beatsAnySet($0, window[0]) }
            if isFlat && !leadsToIncrease {
                let range = hadRepetitionReset ? nil : repRange
                let resetReps = range.flatMap { reducedReps(for: session, in: $0) }
                stagnation = Stagnation(resetReps: resetReps)
            } else {
                stagnation = nil
            }
        }
        return stagnation
    }

    private static func hasSameWeight(_ lhs: WorkoutSet, _ rhs: WorkoutSet) -> Bool {
        switch (lhs.weight, rhs.weight) {
        case let (left?, right?):
            return WeightMath.areEqual(left, right)
        case (nil, nil):
            return true
        default:
            return false
        }
    }

    private static func isAtUpperEnd(_ session: [WorkoutSet], of repRange: RepRange) -> Bool {
        session.allSatisfy { hasSameWeight($0, session[0]) && ($0.reps ?? 0) >= repRange.max }
    }

    /// More repetitions, or more load with at least `minReps` repetitions.
    private static func beats(
        _ set: WorkoutSet,
        _ baseline: WorkoutSet,
        kind: WeightKind,
        minReps: Int
    ) -> Bool {
        let reps = set.reps ?? 0
        if reps > (baseline.reps ?? 0) { return true }
        guard let weight = set.weight, let baselineWeight = baseline.weight else { return false }
        return reps >= minReps
            && WeightMath.isLighterLoad(baselineWeight, than: weight, kind: kind)
    }

    /// At least one repetition less per set on average, as after a repetition reset.
    private static func dropsRepetitions(
        _ session: [WorkoutSet],
        after previous: [WorkoutSet]
    ) -> Bool {
        let dropped = zip(session, previous).map { ($1.reps ?? 0) - ($0.reps ?? 0) }
        return dropped.reduce(0, +) >= dropped.count
    }

    /// Fewer repetitions for sets that are all close to the upper end of the range, else `nil`.
    private static func reducedReps(for sets: [WorkoutSet], in repRange: RepRange) -> [Int]? {
        let width = repRange.max - repRange.min
        guard width >= 2, sets.allSatisfy({ hasSameWeight($0, sets[0]) }) else { return nil }
        let step = width < 4 ? 1 : 2
        let reps = sets.map { min($0.reps ?? 0, repRange.max) }
        let missing = reps.map { repRange.max - $0 }
        guard missing.allSatisfy({ $0 <= step }), missing.reduce(0, +) <= sets.count else {
            return nil
        }
        return reps.map { $0 - step }
    }

    /// Computes a reset load that is lighter by `reduction` (more assistance for assisted), rounded with ties down
    /// and at least one step lighter than the working weight. Returns `nil` if there is no lighter load.
    public static func computeResetWeight(
        from workingWeight: Double?,
        variant: Variant,
        reduction: Double = 0.1
    ) -> Double? {
        guard variant.weightKind != .bodyweight, let workingWeight else { return nil }
        let factor = variant.weightKind == .assisted ? 1 + reduction : 1 - reduction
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
