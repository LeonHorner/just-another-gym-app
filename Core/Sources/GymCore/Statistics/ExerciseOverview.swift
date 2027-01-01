import Foundation

/// What the development of a variant is measured by.
public enum TrendMetric: Sendable, Equatable {
    /// Estimated 1RM in kilograms.
    case estimated1RM
    /// Repetitions, for variants that were only trained without additional weight.
    case reps
    /// Assistance in kilograms as a negative number, because less assistance is more load.
    case assistance
}

/// Latest top set of a variant and its development in a period.
public struct VariantTrend: Sendable, Equatable, Identifiable {
    public var id: UUID { variantId }
    public var variantId: UUID
    public var lastTrainedAt: Date
    /// Top set of the last session, with the weight as it was logged.
    public var topSetWeight: Double
    public var topSetReps: Int
    public var metric: TrendMetric
    /// One value per session in the period, oldest first. A higher value is always better.
    public var values: [Double]

    /// Nil when there are not two sessions in the period to compare.
    public var change: Double? {
        guard values.count > 1, let first = values.first, let last = values.last else { return nil }
        return WeightMath.normalized(last - first)
    }

    public init(
        variantId: UUID,
        lastTrainedAt: Date,
        topSetWeight: Double,
        topSetReps: Int,
        metric: TrendMetric,
        values: [Double]
    ) {
        self.variantId = variantId
        self.lastTrainedAt = lastTrainedAt
        self.topSetWeight = topSetWeight
        self.topSetReps = topSetReps
        self.metric = metric
        self.values = values
    }
}

/// An exercise of a training day with the variant that stands for it.
public struct PlannedExerciseTrend: Sendable, Equatable, Identifiable {
    public var id: UUID { exerciseId }
    public var exerciseId: UUID
    /// Nil when the exercise was never trained.
    public var trend: VariantTrend?
    public var isStagnating: Bool

    public init(exerciseId: UUID, trend: VariantTrend?, isStagnating: Bool = false) {
        self.exerciseId = exerciseId
        self.trend = trend
        self.isStagnating = isStagnating
    }
}

/// The exercises of one day of the active plan.
public struct PlannedDayTrends: Sendable, Equatable, Identifiable {
    public var id: UUID { dayId }
    public var dayId: UUID
    public var dayName: String
    public var exercises: [PlannedExerciseTrend]

    public init(dayId: UUID, dayName: String, exercises: [PlannedExerciseTrend]) {
        self.dayId = dayId
        self.dayName = dayName
        self.exercises = exercises
    }
}

/// The exercises that the statistics show without searching for them.
public struct ExerciseOverview: Sendable, Equatable {
    /// How many recently trained variants are listed at most.
    public static let recentLimit = 6

    /// In the order in which they were pinned.
    public var pinned: [VariantTrend]
    /// The days of the active plan that have exercises.
    public var days: [PlannedDayTrends]
    /// The day to show first: the one trained last, otherwise the first one.
    public var initialDayId: UUID?
    /// Trained lately, but neither pinned nor shown for a day.
    public var recent: [VariantTrend]

    public init(
        pinned: [VariantTrend],
        days: [PlannedDayTrends],
        initialDayId: UUID?,
        recent: [VariantTrend]
    ) {
        self.pinned = pinned
        self.days = days
        self.initialDayId = initialDayId
        self.recent = recent
    }
}

extension StatisticsEngine {
    /// What `points` of a variant with this kind of weight can be compared by.
    public static func trendMetric(
        of points: [VariantProgressPoint],
        kind: WeightKind
    ) -> TrendMetric {
        if kind == .assisted { return .assistance }
        return points.contains { $0.estimated1RM > 0 } ? .estimated1RM : .reps
    }

    /// The development of every variant with logged working sets, the one trained last first.
    public static func variantTrends(
        variants: [Variant],
        sessions: [WorkoutSession],
        now: Date,
        calendar: Calendar,
        period: StatisticsPeriod = .twelveWeeks
    ) -> [VariantTrend] {
        let windowStart = calendar.date(byAdding: .day, value: -period.dayCount, to: now) ?? now
        // Stored data can repeat an id after an import by an earlier version. The first entry
        // counts.
        let variantByID = Dictionary(
            variants.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        var pointsByVariant: [UUID: [VariantProgressPoint]] = [:]
        for session in sessions.sorted(by: { $0.startedAt < $1.startedAt })
        where session.startedAt <= now {
            for (variantId, exercises) in Dictionary(grouping: session.exercises, by: \.variantId) {
                guard let kind = variantByID[variantId]?.weightKind,
                    let point = progressPoint(of: session, exercises: exercises, kind: kind)
                else { continue }
                pointsByVariant[variantId, default: []].append(point)
            }
        }

        return pointsByVariant.compactMap { variantId, points -> VariantTrend? in
            guard let last = points.last, let kind = variantByID[variantId]?.weightKind else {
                return nil
            }
            let inPeriod = points.filter { $0.date >= windowStart }
            let metric = trendMetric(of: inPeriod.isEmpty ? points : inPeriod, kind: kind)
            return VariantTrend(
                variantId: variantId,
                lastTrainedAt: last.date,
                topSetWeight: last.topSetWeight,
                topSetReps: last.topSetReps,
                metric: metric,
                values: inPeriod.map { point in
                    switch metric {
                    case .estimated1RM: point.estimated1RM
                    case .reps: Double(point.topSetReps)
                    case .assistance: 0 - point.topSetWeight
                    }
                }
            )
        }
        .sorted {
            $0.lastTrainedAt != $1.lastTrainedAt
                ? $0.lastTrainedAt > $1.lastTrainedAt
                : $0.variantId.uuidString < $1.variantId.uuidString
        }
    }

    /// Chooses the exercises to show first: pinned ones, those of the active plan and others that were trained in the
    /// period. Without any of them, the last trained ones are listed however long ago that was.
    ///
    /// - Parameters:
    ///   - trends: The result of `variantTrends`.
    ///   - trainingDays: The days of the active plan.
    public static func exerciseOverview(
        trends: [VariantTrend],
        variants: [Variant],
        sessions: [WorkoutSession],
        trainingDays: [TrainingDay],
        pinnedVariantIds: [UUID],
        stagnating: [StagnatingVariant]
    ) -> ExerciseOverview {
        let trendByVariant = Dictionary(uniqueKeysWithValues: trends.map { ($0.variantId, $0) })
        let variantsByExercise = Dictionary(grouping: variants, by: \.exerciseId)
        let dayIds = Set(trainingDays.map(\.id))
        let latestFirst = sessions.sorted { $0.startedAt > $1.startedAt }

        let days = trainingDays.filter { !$0.exercises.isEmpty }.map { day in
            let usedOnDay =
                latestFirst
                .filter { $0.trainingDayId == day.id }
                .flatMap { $0.exercises.map(\.variantId) }
            var listed = Set<UUID>()
            let exercises = day.exercises
                .filter { listed.insert($0.exerciseId).inserted }
                .map { planned -> PlannedExerciseTrend in
                    let candidates = Set(
                        (variantsByExercise[planned.exerciseId] ?? []).map(\.id)
                            .filter { trendByVariant[$0] != nil }
                    )
                    // The variant of this day, because another day can use a different one.
                    let trend =
                        usedOnDay.first(where: candidates.contains).flatMap { trendByVariant[$0] }
                        ?? trends.first { candidates.contains($0.variantId) }
                    return PlannedExerciseTrend(
                        exerciseId: planned.exerciseId,
                        trend: trend,
                        isStagnating: stagnating.contains { item in
                            item.variantId == trend?.variantId
                                && (item.trainingDayId == day.id
                                    || item.trainingDayId.map { !dayIds.contains($0) } ?? true)
                        }
                    )
                }
            return PlannedDayTrends(dayId: day.id, dayName: day.name, exercises: exercises)
        }

        let pinned = pinnedVariantIds.compactMap { trendByVariant[$0] }
        let shown = Set(
            pinned.map(\.variantId)
                + days.flatMap { $0.exercises.compactMap(\.trend?.variantId) }
        )
        let others = trends.filter { !shown.contains($0.variantId) }
        let lately = others.filter { !$0.values.isEmpty }
        let recent = lately.isEmpty && shown.isEmpty ? others : lately

        return ExerciseOverview(
            pinned: pinned,
            days: days,
            initialDayId: latestFirst.lazy.compactMap(\.trainingDayId)
                .first { id in days.contains { $0.dayId == id } } ?? days.first?.dayId,
            recent: Array(recent.prefix(ExerciseOverview.recentLimit))
        )
    }
}
