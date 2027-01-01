import Foundation

/// Rolling window used for muscle-group volume statistics.
public enum StatisticsPeriod: String, Codable, Sendable, CaseIterable, Equatable {
    case week
    case fourWeeks
    case twelveWeeks

    public var dayCount: Int {
        switch self {
        case .week: return 7
        case .fourWeeks: return 28
        case .twelveWeeks: return 84
        }
    }

    public var weekCount: Double {
        Double(dayCount) / 7.0
    }
}

/// Aggregated working sets and tonnage for one muscle group within a period.
public struct MuscleVolume: Sendable, Equatable, Identifiable {
    public var id: String { muscle }
    public var muscle: String
    /// Effective weekly working sets (primary counts `1.0`, secondary counts `0.5`).
    public var workingSets: Double
    /// Effective weekly tonnage in kilograms (primary counts `1.0`, secondary counts `0.5`).
    public var tonnage: Double

    public init(muscle: String, workingSets: Double, tonnage: Double) {
        self.muscle = muscle
        self.workingSets = workingSets
        self.tonnage = tonnage
    }
}

/// One historical data point for a variant's progress chart.
public struct VariantProgressPoint: Sendable, Equatable, Identifiable {
    public var id: UUID { sessionId }
    public var sessionId: UUID
    public var date: Date
    public var topSetWeight: Double
    public var topSetReps: Int
    public var estimated1RM: Double

    public init(
        sessionId: UUID,
        date: Date,
        topSetWeight: Double,
        topSetReps: Int,
        estimated1RM: Double
    ) {
        self.sessionId = sessionId
        self.date = date
        self.topSetWeight = topSetWeight
        self.topSetReps = topSetReps
        self.estimated1RM = estimated1RM
    }
}

/// A weight-and-repetition pair used in personal record summaries.
public struct WeightRepsRecord: Codable, Sendable, Equatable {
    public var weight: Double
    public var reps: Int

    public init(weight: Double, reps: Int) {
        self.weight = weight
        self.reps = reps
    }
}

/// All-time personal records for a single exercise variant.
public struct VariantRecords: Sendable, Equatable {
    public var bestWeight: Double
    public var bestWeightReps: Int
    public var bestRepsAtWeight: WeightRepsRecord
    public var bestEstimated1RM: Double

    public init(
        bestWeight: Double,
        bestWeightReps: Int,
        bestRepsAtWeight: WeightRepsRecord,
        bestEstimated1RM: Double
    ) {
        self.bestWeight = bestWeight
        self.bestWeightReps = bestWeightReps
        self.bestRepsAtWeight = bestRepsAtWeight
        self.bestEstimated1RM = bestEstimated1RM
    }
}

/// Days elapsed since a specific plan training day was last performed.
public struct DayRecency: Sendable, Equatable, Identifiable {
    public var id: UUID { dayId }
    public var dayId: UUID
    public var dayName: String
    public var daysSinceLastSession: Int?

    public init(dayId: UUID, dayName: String, daysSinceLastSession: Int?) {
        self.dayId = dayId
        self.dayName = dayName
        self.daysSinceLastSession = daysSinceLastSession
    }
}

/// Training frequency summary over a rolling window (defaults to 12 weeks).
public struct FrequencySummary: Sendable, Equatable {
    public var sessionsPerWeek: Double
    public var totalSessionsInWindow: Int
    public var daysSinceTrainingDay: [DayRecency]

    public init(
        sessionsPerWeek: Double,
        totalSessionsInWindow: Int,
        daysSinceTrainingDay: [DayRecency]
    ) {
        self.sessionsPerWeek = sessionsPerWeek
        self.totalSessionsInWindow = totalSessionsInWindow
        self.daysSinceTrainingDay = daysSinceTrainingDay
    }
}

/// Summary of a variant currently flagged for stagnation on a training day.
public struct StagnatingVariant: Sendable, Equatable, Identifiable {
    public var id: [UUID?] { [variantId, trainingDayId] }
    public var variantId: UUID
    /// `nil` when the variant was last trained in a free workout and is on no current training day.
    public var trainingDayId: UUID?
    public var workingWeight: Double
    public var resetWeight: Double?
    /// Repetitions per set for a reset at the same weight, instead of `resetWeight`.
    public var resetReps: [Int]?
    public var sessionsWithoutProgress: Int
    /// Unit in which the working weight was entered and the reset weight can be loaded.
    public var weightUnit: WeightUnit

    public init(
        variantId: UUID,
        trainingDayId: UUID? = nil,
        workingWeight: Double,
        resetWeight: Double?,
        resetReps: [Int]? = nil,
        sessionsWithoutProgress: Int,
        weightUnit: WeightUnit = .kg
    ) {
        self.variantId = variantId
        self.trainingDayId = trainingDayId
        self.workingWeight = workingWeight
        self.resetWeight = resetWeight
        self.resetReps = resetReps
        self.sessionsWithoutProgress = sessionsWithoutProgress
        self.weightUnit = weightUnit
    }
}

/// Pure, clock-injected statistical calculations over training history.
public enum StatisticsEngine {
    /// Estimates 1-repetition maximum using the Epley formula.
    public static func estimated1RM(weight: Double, reps: Int) -> Double {
        guard weight > 0, reps > 0 else { return 0 }
        if reps == 1 { return WeightMath.normalized(weight) }
        return WeightMath.normalized(weight * (1.0 + Double(reps) / 30.0))
    }

    /// Computes weekly-averaged effective working sets and tonnage per muscle group for `period`.
    /// Primary muscles count `1.0`; secondary muscles count `0.5`. Warm-up sets are excluded.
    public static func muscleVolume(
        sessions: [WorkoutSession],
        variants: [Variant],
        exercises: [Exercise],
        period: StatisticsPeriod,
        now: Date,
        calendar: Calendar
    ) -> [MuscleVolume] {
        guard let windowStart = calendar.date(byAdding: .day, value: -period.dayCount, to: now)
        else {
            return []
        }
        // Stored data can repeat an id after an import by an earlier version. The first entry
        // counts.
        let variantByID = Dictionary(
            variants.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let exerciseByID = Dictionary(
            exercises.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        var totalsByMuscle: [String: (sets: Double, tonnage: Double)] = [:]

        for session in sessions where session.startedAt >= windowStart && session.startedAt <= now {
            for sessionExercise in session.exercises {
                guard
                    let variant = variantByID[sessionExercise.variantId],
                    let exercise = exerciseByID[variant.exerciseId]
                else {
                    continue
                }
                let workingSets = sessionExercise.sets.filter { $0.type == .working }
                guard !workingSets.isEmpty else { continue }

                let setCount = Double(workingSets.count)
                let setTonnage = workingSets.reduce(0.0) { acc, set in
                    let load = set.weight ?? 0
                    let reps = Double(set.reps ?? 0)
                    return acc + max(0, load) * max(0, reps)
                }

                for muscle in exercise.primaryMuscles {
                    let current = totalsByMuscle[muscle] ?? (0, 0)
                    totalsByMuscle[muscle] = (current.sets + setCount, current.tonnage + setTonnage)
                }
                for muscle in exercise.secondaryMuscles
                where !exercise.primaryMuscles.contains(muscle) {
                    let current = totalsByMuscle[muscle] ?? (0, 0)
                    totalsByMuscle[muscle] = (
                        current.sets + setCount * 0.5,
                        current.tonnage + setTonnage * 0.5
                    )
                }
            }
        }

        let weeks = period.weekCount
        return
            totalsByMuscle
            .map { muscle, totals in
                MuscleVolume(
                    muscle: muscle,
                    workingSets: WeightMath.normalized(totals.sets / weeks),
                    tonnage: WeightMath.normalized(totals.tonnage / weeks)
                )
            }
            .sorted { lhs, rhs in
                if !WeightMath.areEqual(lhs.workingSets, rhs.workingSets) {
                    return lhs.workingSets > rhs.workingSets
                }
                return lhs.muscle < rhs.muscle
            }
    }

    /// Returns chronological progress points (top set & Epley 1RM) for one variant across all history. With assistance,
    /// the top set is the one with the least of it, and there is no estimated 1RM.
    public static func progress(
        for variantId: UUID,
        in sessions: [WorkoutSession],
        kind: WeightKind = .absolute
    ) -> [VariantProgressPoint] {
        sessions
            .sorted { $0.startedAt < $1.startedAt }
            .compactMap { session in
                progressPoint(
                    of: session,
                    exercises: session.exercises.filter { $0.variantId == variantId },
                    kind: kind
                )
            }
    }

    /// `exercises` are the entries of one variant in `session`.
    static func progressPoint(
        of session: WorkoutSession,
        exercises: [SessionExercise],
        kind: WeightKind
    ) -> VariantProgressPoint? {
        let workingSets = exercises.flatMap { $0.sets.filter { $0.type == .working } }
        let topSet =
            kind == .assisted
            ? setWithLeastAssistance(in: workingSets) : bestSetByEstimated1RM(in: workingSets)
        return topSet.map { topSet in
            VariantProgressPoint(
                sessionId: session.id,
                date: session.startedAt,
                topSetWeight: WeightMath.normalized(topSet.weight),
                topSetReps: topSet.reps,
                estimated1RM: kind == .assisted
                    ? 0 : estimated1RM(weight: topSet.weight, reps: topSet.reps)
            )
        }
    }

    /// Computes all-time personal records for a single variant.
    public static func records(
        for variantId: UUID,
        in sessions: [WorkoutSession]
    ) -> VariantRecords? {
        var bestWeight = -1.0
        var bestWeightReps = 0
        var bestReps = -1
        var bestRepsWeight = 0.0
        var best1RM = -1.0

        for session in sessions {
            for sessionExercise in session.exercises where sessionExercise.variantId == variantId {
                for set in sessionExercise.sets where set.type == .working {
                    guard let reps = set.reps, reps > 0 else { continue }
                    let weight = max(0, set.weight ?? 0)
                    let e1rm = estimated1RM(weight: weight, reps: reps)

                    if weight > bestWeight + WeightMath.epsilon
                        || (WeightMath.areEqual(weight, bestWeight) && reps > bestWeightReps)
                    {
                        bestWeight = weight
                        bestWeightReps = reps
                    }
                    if reps > bestReps
                        || (reps == bestReps && weight > bestRepsWeight + WeightMath.epsilon)
                    {
                        bestReps = reps
                        bestRepsWeight = weight
                    }
                    if e1rm > best1RM + WeightMath.epsilon {
                        best1RM = e1rm
                    }
                }
            }
        }

        guard bestWeight >= 0, bestReps >= 0, best1RM >= 0 else { return nil }
        return VariantRecords(
            bestWeight: WeightMath.normalized(bestWeight),
            bestWeightReps: bestWeightReps,
            bestRepsAtWeight: WeightRepsRecord(
                weight: WeightMath.normalized(bestRepsWeight),
                reps: bestReps
            ),
            bestEstimated1RM: WeightMath.normalized(best1RM)
        )
    }

    /// Computes 12-week session frequency (including free workouts) and days since each plan day.
    public static func frequency(
        sessions: [WorkoutSession],
        activePlanVersion: PlanVersion?,
        now: Date,
        calendar: Calendar,
        period: StatisticsPeriod = .twelveWeeks
    ) -> FrequencySummary {
        let windowStart = calendar.date(byAdding: .day, value: -period.dayCount, to: now) ?? now
        let countInWindow = sessions.filter {
            $0.startedAt >= windowStart && $0.startedAt <= now
        }.count
        let perWeek = WeightMath.normalized(Double(countInWindow) / period.weekCount)

        let todayStart = calendar.startOfDay(for: now)
        let recencies: [DayRecency] = (activePlanVersion?.days ?? []).map { day in
            let lastSession =
                sessions
                .filter { $0.trainingDayId == day.id && $0.startedAt <= now }
                .max { $0.startedAt < $1.startedAt }
            let daysSince: Int? = lastSession.flatMap { session in
                let sessionDay = calendar.startOfDay(for: session.startedAt)
                return calendar.dateComponents([.day], from: sessionDay, to: todayStart).day
            }
            return DayRecency(
                dayId: day.id,
                dayName: day.name,
                daysSinceLastSession: daysSince.map { max(0, $0) }
            )
        }

        return FrequencySummary(
            sessionsPerWeek: perWeek,
            totalSessionsInWindow: countInWindow,
            daysSinceTrainingDay: recencies
        )
    }

    /// Lists all variants that currently meet the stagnation rule (three sessions without progress). Each of
    /// `currentTrainingDays` with the variant is judged on its own, like the suggestions of that day. A variant on
    /// none of them is judged for the day of its last session. With `options` that lead to a heavier start, the
    /// variant is not listed.
    public static func stagnatingVariants(
        variants: [Variant],
        sessions: [WorkoutSession],
        currentTrainingDays: [TrainingDay] = [],
        options: ProgressionOptions = ProgressionOptions()
    ) -> [StagnatingVariant] {
        variants.flatMap { variant -> [StagnatingVariant] in
            let uses = sessions.filter { session in
                session.exercises.contains {
                    $0.variantId == variant.id && $0.sets.contains { $0.type == .working }
                }
            }
            guard let lastUse = uses.max(by: { $0.startedAt < $1.startedAt }) else {
                return []
            }
            let trainedDayIds = Set(uses.compactMap(\.trainingDayId))
            let currentDays = currentTrainingDays.filter { trainedDayIds.contains($0.id) }
            guard !currentDays.isEmpty else {
                let flagged = stagnation(
                    of: variant,
                    onTrainingDay: lastUse.trainingDayId,
                    planned: nil,
                    sessions: uses,
                    options: options
                )
                return flagged.map { [$0] } ?? []
            }
            return currentDays.compactMap { day in
                stagnation(
                    of: variant,
                    onTrainingDay: day.id,
                    planned: day.exercises.first { $0.exerciseId == variant.exerciseId },
                    sessions: uses,
                    options: options
                )
            }
        }
    }

    private static func stagnation(
        of variant: Variant,
        onTrainingDay trainingDayId: UUID?,
        planned: PlanExercise?,
        sessions: [WorkoutSession],
        options: ProgressionOptions
    ) -> StagnatingVariant? {
        let history = sessions.workingSetHistory(
            ofVariant: variant.id,
            onTrainingDay: trainingDayId
        )
        guard let lastWeight = history.last?.first?.weight else { return nil }
        let unit = WeightUnit.entryUnit(ofKilograms: lastWeight)
        let loadableHistory = history.map { variant.loadableSets($0, in: unit) }
        if options.startsAtBestSet, let planned, let last = loadableHistory.last,
            ProgressionEngine.betterLaterSetIndex(
                in: last,
                kind: variant.weightKind,
                repRange: planned.repRange
            ) != nil
        {
            return nil
        }
        guard
            let stagnation = ProgressionEngine.detectStagnation(
                in: loadableHistory,
                kind: variant.weightKind,
                repRange: planned?.repRange
            )
        else { return nil }
        let resetReps = planned.flatMap {
            stagnation.plannedResetReps(plannedSets: $0.sets, repRange: $0.repRange)
        }
        let resetWeight =
            resetReps == nil
            ? ProgressionEngine.computeResetWeight(
                from: unit.value(fromKilograms: lastWeight),
                variant: variant.expressed(in: unit)
            )
            : nil
        return StagnatingVariant(
            variantId: variant.id,
            trainingDayId: trainingDayId,
            workingWeight: lastWeight,
            resetWeight: resetWeight.map { variant.kilograms(fromValue: $0, in: unit) },
            resetReps: resetReps,
            sessionsWithoutProgress: ProgressionEngine.stagnationSessionCount,
            weightUnit: unit
        )
    }

    private static func setWithLeastAssistance(
        in sets: [WorkoutSet]
    ) -> (weight: Double, reps: Int)? {
        sets
            .compactMap { set in
                set.reps.flatMap { $0 > 0 ? (weight: max(0, set.weight ?? 0), reps: $0) : nil }
            }
            .max {
                WeightMath.areEqual($0.weight, $1.weight)
                    ? $0.reps < $1.reps : $0.weight > $1.weight
            }
    }

    /// Without weight, the set with the most repetitions.
    static func bestSetByEstimated1RM(in sets: [WorkoutSet]) -> (weight: Double, reps: Int)? {
        var best: (weight: Double, reps: Int, e1rm: Double)?
        for set in sets {
            guard let reps = set.reps, reps > 0 else { continue }
            let weight = max(0, set.weight ?? 0)
            let score = estimated1RM(weight: weight, reps: reps)
            if let current = best {
                if score > current.e1rm + WeightMath.epsilon
                    || (WeightMath.areEqual(score, current.e1rm)
                        && (weight > current.weight + WeightMath.epsilon
                            || (WeightMath.areEqual(weight, current.weight)
                                && reps > current.reps)))
                {
                    best = (weight, reps, score)
                }
            } else {
                best = (weight, reps, score)
            }
        }
        return best.map { ($0.weight, $0.reps) }
    }
}
