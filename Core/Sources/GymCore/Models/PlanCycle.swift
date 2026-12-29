import Foundation

/// State of a training day in the current cycle.
public enum PlanDayState: Sendable, Equatable {
    case trained
    case skipped
    case next
    case open
    /// A workout of this day is running.
    case running
}

/// What starting a day means that was already finished before.
public enum PlanDayRestart: Sendable, Equatable {
    /// The day was already trained in the current cycle, so the cycle does not advance.
    case alreadyTrained
    /// The day was skipped, so training it now makes it up.
    case makesUpSkip
}

/// Where the user is in the rotation of a plan.
public struct PlanCycleStatus: Sendable, Equatable {
    /// Number of the current cycle, starting at 1.
    public var number: Int
    /// Days of the latest plan version trained in the current cycle.
    public var trainedDayIds: Set<UUID>
    /// Days of the latest plan version skipped, and not trained, in the current cycle.
    public var skippedDayIds: Set<UUID>
    public var totalDayCount: Int
    public var nextDay: TrainingDay
    /// Most recent skip that can still be undone: from the current cycle, or the skip that completed
    /// the previous cycle as long as the current cycle is untouched.
    public var undoableSkip: SkippedTrainingDay?
    /// Planned number of cycles; nil for a plan without an end.
    public var durationCycles: Int?

    public var completedCycleCount: Int { number - 1 }
    public var finishedDayCount: Int { trainedDayIds.count + skippedDayIds.count }

    /// True once all planned cycles are complete. The plan can still be continued.
    public var isDurationCompleted: Bool {
        durationCycles.map { completedCycleCount >= $0 } ?? false
    }

    /// `runningDayId` is the day of the running workout, if there is one.
    public func state(ofDay dayId: UUID, runningDayId: UUID? = nil) -> PlanDayState {
        if dayId == runningDayId { return .running }
        if trainedDayIds.contains(dayId) { return .trained }
        if skippedDayIds.contains(dayId) { return .skipped }
        return nextDay.id == dayId ? .next : .open
    }

    /// Nil for a day that simply counts for the current cycle. Includes the day whose skip completed
    /// the previous cycle: training it next still belongs to that cycle.
    public func restart(ofDay dayId: UUID) -> PlanDayRestart? {
        if trainedDayIds.contains(dayId) { return .alreadyTrained }
        if skippedDayIds.contains(dayId) { return .makesUpSkip }
        // With a single training day, a workout after the skip counts for the new cycle.
        return totalDayCount > 1 && undoableSkip?.trainingDayId == dayId ? .makesUpSkip : nil
    }

    public init(
        number: Int,
        trainedDayIds: Set<UUID>,
        skippedDayIds: Set<UUID>,
        totalDayCount: Int,
        nextDay: TrainingDay,
        undoableSkip: SkippedTrainingDay?,
        durationCycles: Int? = nil
    ) {
        self.number = number
        self.trainedDayIds = trainedDayIds
        self.skippedDayIds = skippedDayIds
        self.totalDayCount = totalDayCount
        self.nextDay = nextDay
        self.undoableSkip = undoableSkip
        self.durationCycles = durationCycles
    }
}

/// Derives the training cycle of a plan. A cycle is complete once every training day was trained or
/// skipped, independent of weekdays and calendar weeks.
public enum PlanCycle {
    /// Returns nil when the latest version has no training days. Free workouts and sessions of other
    /// plans are ignored.
    public static func status(of plan: Plan, sessions: [WorkoutSession]) -> PlanCycleStatus? {
        guard let latest = plan.latestVersion, let firstDay = latest.days.first else { return nil }

        var progress = Progress()
        for event in events(of: plan, sessions: sessions) {
            progress.record(event)
            progress.completeCycleIfNeeded(days: event.version.days)
        }
        // A newer version may no longer contain the days that were still open.
        progress.completeCycleIfNeeded(days: latest.days)

        let latestIds = Set(latest.days.map(\.id))
        return PlanCycleStatus(
            number: progress.number,
            trainedDayIds: progress.trained.intersection(latestIds),
            skippedDayIds: Set(progress.skips.map(\.trainingDayId)).subtracting(progress.trained)
                .intersection(latestIds),
            totalDayCount: latest.days.count,
            nextDay: nextOpenDay(
                in: latest.days,
                after: progress.lastDayId,
                finished: progress.finished
            ) ?? firstDay,
            undoableSkip: progress.undoableSkip.flatMap {
                latestIds.contains($0.trainingDayId) ? $0 : nil
            },
            durationCycles: plan.durationCycles.flatMap { $0 >= 1 ? $0 : nil }
        )
    }

    /// First open day after the last finished one in the fixed order, starting over at the end.
    private static func nextOpenDay(
        in days: [TrainingDay],
        after lastDayId: UUID?,
        finished: Set<UUID>
    ) -> TrainingDay? {
        let start = days.firstIndex { $0.id == lastDayId }.map { $0 + 1 } ?? 0
        return (days[start...] + days[..<start]).first { !finished.contains($0.id) }
    }

    // MARK: - Events

    private struct Event {
        var date: Date
        var dayId: UUID
        var skip: SkippedTrainingDay?
        var version: PlanVersion
    }

    private static func events(of plan: Plan, sessions: [WorkoutSession]) -> [Event] {
        let versions = plan.versions.sorted { $0.createdAt < $1.createdAt }
        /// The version the day belonged to at that time, because an edited plan keeps the ids of its days.
        func planVersion(containing dayId: UUID, id: UUID?, at date: Date) -> PlanVersion? {
            let candidates = versions.filter { $0.days.contains { $0.id == dayId } }
            return candidates.first { $0.id == id }
                ?? candidates.last { $0.createdAt <= date }
                ?? candidates.first
        }

        var events: [Event] = sessions.compactMap { session in
            guard
                let dayId = session.trainingDayId,
                let version = planVersion(
                    containing: dayId,
                    id: session.planVersionId,
                    at: session.startedAt
                )
            else { return nil }
            return Event(date: session.startedAt, dayId: dayId, skip: nil, version: version)
        }
        events += plan.skippedDays.compactMap { skip in
            guard
                let version = planVersion(
                    containing: skip.trainingDayId,
                    id: nil,
                    at: skip.skippedAt
                )
            else { return nil }
            return Event(
                date: skip.skippedAt,
                dayId: skip.trainingDayId,
                skip: skip,
                version: version
            )
        }
        return events.sorted { $0.date < $1.date }
    }

    // MARK: - Progress

    private struct Progress {
        var number = 1
        var trained: Set<UUID> = []
        var skips: [SkippedTrainingDay] = []
        var lastDayId: UUID?
        /// The skip that completed the previous cycle, while nothing happened in the current one.
        var completingSkip: SkippedTrainingDay?

        var finished: Set<UUID> {
            trained.union(skips.map(\.trainingDayId))
        }

        var undoableSkip: SkippedTrainingDay? {
            finished.isEmpty ? completingSkip : skips.last { !trained.contains($0.trainingDayId) }
        }

        mutating func record(_ event: Event) {
            if let skip = event.skip {
                skips.append(skip)
            } else if event.dayId == completingSkip?.trainingDayId, event.version.days.count > 1 {
                // Training the skipped day after all still belongs to the cycle that the skip completed.
                completingSkip = nil
                return
            } else {
                trained.insert(event.dayId)
            }
            completingSkip = nil
            lastDayId = event.dayId
        }

        mutating func completeCycleIfNeeded(days: [TrainingDay]) {
            guard !finished.isEmpty, days.allSatisfy({ finished.contains($0.id) }) else { return }
            completingSkip = skips.last {
                $0.trainingDayId == lastDayId && !trained.contains($0.trainingDayId)
            }
            number += 1
            trained = []
            skips = []
        }
    }
}
