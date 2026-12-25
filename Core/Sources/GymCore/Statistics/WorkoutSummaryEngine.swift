import Foundation

/// One way in which a variant went better than before.
public enum WorkoutImprovement: Sendable, Equatable, Hashable {
    /// Heavier top set than in the previous session (for assisted variants: less assistance).
    case moreWeight(from: Double, to: Double)
    /// Additional repetitions at the same top weight, compared set by set with the previous session.
    case moreReps(Int)
    /// Heaviest load ever logged for this variant.
    case recordWeight(Double)
    /// Most repetitions in one set ever logged for a body weight variant.
    case recordReps(Int)
    /// Highest estimated one-repetition maximum ever reached with this variant.
    case recordEstimated1RM(Double)

    /// True for all-time bests, false for progress over the previous session only.
    public var isRecord: Bool {
        switch self {
        case .moreWeight, .moreReps: return false
        case .recordWeight, .recordReps, .recordEstimated1RM: return true
        }
    }

    /// Converts numbers in `unit` to kilograms.
    func inKilograms(from unit: WeightUnit) -> WorkoutImprovement {
        switch self {
        case .moreWeight(let from, let to):
            return .moreWeight(
                from: unit.kilograms(fromValue: from),
                to: unit.kilograms(fromValue: to)
            )
        case .recordWeight(let weight):
            return .recordWeight(unit.kilograms(fromValue: weight))
        case .recordEstimated1RM(let weight):
            return .recordEstimated1RM(unit.kilograms(fromValue: weight))
        case .moreReps, .recordReps:
            return self
        }
    }
}

/// What was logged for one variant in a finished workout and what improved.
public struct ExerciseSummary: Sendable, Equatable, Identifiable {
    public var id: UUID { variantId }
    public var variantId: UUID
    public var workingSets: [WorkoutSet]
    /// False when the variant was trained for the first time, so there is nothing to compare with.
    public var hasPreviousSession: Bool
    public var improvements: [WorkoutImprovement]

    public init(
        variantId: UUID,
        workingSets: [WorkoutSet],
        hasPreviousSession: Bool,
        improvements: [WorkoutImprovement]
    ) {
        self.variantId = variantId
        self.workingSets = workingSets
        self.hasPreviousSession = hasPreviousSession
        self.improvements = improvements
    }
}

/// Key figures of a finished workout.
public struct WorkoutSummary: Sendable, Equatable {
    public var durationSeconds: Int?
    public var workingSetCount: Int
    /// Sum of weight × repetitions. Assistance is not lifted weight and does not count.
    public var tonnage: Double
    /// Exercises with at least one working set, in workout order.
    public var exercises: [ExerciseSummary]

    public var improvedExerciseCount: Int {
        exercises.filter { !$0.improvements.isEmpty }.count
    }

    public init(
        durationSeconds: Int?,
        workingSetCount: Int,
        tonnage: Double,
        exercises: [ExerciseSummary]
    ) {
        self.durationSeconds = durationSeconds
        self.workingSetCount = workingSetCount
        self.tonnage = tonnage
        self.exercises = exercises
    }
}

/// Compares a finished workout with the earlier sessions of the same variants.
public enum WorkoutSummaryEngine {
    /// - Parameters:
    ///   - sessions: All logged sessions. `session` itself and later sessions are ignored.
    ///   - unit: Unit of the gym. Weights entered in the other unit are compared by what can be loaded there,
    ///     so that rounding between units is no improvement. All results are in kilograms.
    public static func summarize(
        _ session: WorkoutSession,
        sessions: [WorkoutSession],
        variants: [Variant],
        unit: WeightUnit = .kg
    ) -> WorkoutSummary {
        let variantById = Dictionary(
            variants.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let earlier =
            sessions
            .filter { $0.id != session.id && $0.startedAt < session.startedAt }
            .sorted { $0.startedAt < $1.startedAt }

        var exercises: [ExerciseSummary] = []
        var tonnage = 0.0
        for variantId in orderedVariantIds(in: session) {
            let variant = variantById[variantId]
            let kind = variant?.weightKind ?? .absolute
            let sets = workingSets(of: variantId, in: session)
            guard !sets.isEmpty else { continue }
            let loadable = { (sets: [WorkoutSet]) in variant?.loadableSets(sets, in: unit) ?? sets }
            let resultUnit = variant == nil ? .kg : unit
            let history = earlier.map { workingSets(of: variantId, in: $0) }.filter { !$0.isEmpty }
            exercises.append(
                ExerciseSummary(
                    variantId: variantId,
                    workingSets: sets,
                    hasPreviousSession: !history.isEmpty,
                    improvements: improvements(
                        of: loadable(sets),
                        over: history.map(loadable),
                        kind: kind
                    )
                    .map { $0.inKilograms(from: resultUnit) }
                )
            )
            if kind == .absolute || kind == .added {
                tonnage += sets.reduce(0) {
                    $0 + max(0, $1.weight ?? 0) * Double(max(0, $1.reps ?? 0))
                }
            }
        }

        return WorkoutSummary(
            durationSeconds: session.durationSeconds,
            workingSetCount: exercises.reduce(0) { $0 + $1.workingSets.count },
            tonnage: WeightMath.normalized(tonnage),
            exercises: exercises
        )
    }

    private static func orderedVariantIds(in session: WorkoutSession) -> [UUID] {
        var seen = Set<UUID>()
        return session.exercises.map(\.variantId).filter { seen.insert($0).inserted }
    }

    private static func workingSets(of variantId: UUID, in session: WorkoutSession) -> [WorkoutSet]
    {
        session.exercises
            .filter { $0.variantId == variantId }
            .flatMap(\.sets)
            .filter { $0.type == .working }
    }

    private static func improvements(
        of sets: [WorkoutSet],
        over history: [[WorkoutSet]],
        kind: WeightKind
    ) -> [WorkoutImprovement] {
        guard let previous = history.last else { return [] }
        if kind == .bodyweight {
            var result = moreReps(sets, than: previous)
            let best = sets.compactMap(\.reps).max() ?? 0
            let earlierBest = history.joined().compactMap(\.reps).max() ?? 0
            if best > earlierBest {
                result.append(.recordReps(best))
            }
            return result
        }

        guard let top = topWeight(of: sets, kind: kind),
            let previousTop = topWeight(of: previous, kind: kind)
        else {
            return []
        }
        var result: [WorkoutImprovement] = []
        if isHeavier(top, than: previousTop, kind: kind) {
            result.append(.moreWeight(from: previousTop, to: top))
        } else if WeightMath.areEqual(top, previousTop) {
            result += moreReps(performed(sets, at: top), than: performed(previous, at: top))
        }

        if let earlierTop = topWeight(of: Array(history.joined()), kind: kind),
            isHeavier(top, than: earlierTop, kind: kind)
        {
            result.append(.recordWeight(top))
        }
        // With assistance the logged weight is not the load, so an estimated maximum would be meaningless.
        if kind != .assisted {
            let best = bestEstimated1RM(of: sets)
            if best > bestEstimated1RM(of: Array(history.joined())) + WeightMath.epsilon {
                result.append(.recordEstimated1RM(best))
            }
        }
        return result
    }

    private static func moreReps(_ sets: [WorkoutSet], than previous: [WorkoutSet])
        -> [WorkoutImprovement]
    {
        let gained = zip(sets, previous).reduce(0) { $0 + ($1.0.reps ?? 0) - ($1.1.reps ?? 0) }
        return gained > 0 ? [.moreReps(gained)] : []
    }

    private static func performed(_ sets: [WorkoutSet], at weight: Double) -> [WorkoutSet] {
        sets.filter { set in set.weight.map { WeightMath.areEqual($0, weight) } ?? false }
    }

    /// Hardest weight with at least one repetition: the highest load or the lowest assistance.
    private static func topWeight(of sets: [WorkoutSet], kind: WeightKind) -> Double? {
        let weights = sets.filter { ($0.reps ?? 0) > 0 }.compactMap(\.weight)
        return kind == .assisted ? weights.min() : weights.max()
    }

    private static func isHeavier(_ lhs: Double, than rhs: Double, kind: WeightKind) -> Bool {
        kind == .assisted ? lhs < rhs - WeightMath.epsilon : lhs > rhs + WeightMath.epsilon
    }

    private static func bestEstimated1RM(of sets: [WorkoutSet]) -> Double {
        sets.map { StatisticsEngine.estimated1RM(weight: $0.weight ?? 0, reps: $0.reps ?? 0) }.max()
            ?? 0
    }
}
