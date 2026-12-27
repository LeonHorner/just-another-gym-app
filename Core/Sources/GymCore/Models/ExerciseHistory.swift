import Foundation

/// The working sets of one variant in one workout.
public struct ExerciseHistoryEntry: Sendable, Equatable, Identifiable {
    public struct ID: Hashable, Sendable {
        public let sessionId: UUID
        public let variantId: UUID
    }

    public let session: WorkoutSession
    public let variantId: UUID
    public let sets: [WorkoutSet]
    /// The best set of the variant, in the workout that reached it first. Nil in all others and
    /// while the variant has only one workout.
    public let bestSet: WorkoutSet?

    public var id: ID { ID(sessionId: session.id, variantId: variantId) }
}

extension [WorkoutSession] {
    /// All workouts with one of `variants`, newest first. Each variant has its own best set, because
    /// weights of different equipment are not comparable.
    public func exerciseHistory(of variants: [Variant]) -> [ExerciseHistoryEntry] {
        let kinds = Dictionary(
            variants.map { ($0.id, $0.weightKind) },
            uniquingKeysWith: { first, _ in first }
        )
        var uses: [(session: WorkoutSession, variantId: UUID, sets: [WorkoutSet])] = []
        for session in sorted(by: { $0.startedAt > $1.startedAt }) {
            let firstOfSession = uses.count
            for exercise in session.exercises where kinds[exercise.variantId] != nil {
                let sets = exercise.sets.filter { $0.type == .working }
                guard !sets.isEmpty else { continue }
                if let index = uses[firstOfSession...].firstIndex(
                    where: { $0.variantId == exercise.variantId }
                ) {
                    uses[index].sets += sets
                } else {
                    uses.append((session, exercise.variantId, sets))
                }
            }
        }

        var best: [UUID: (index: Int, set: WorkoutSet)] = [:]
        for (index, use) in uses.enumerated().reversed() {
            guard let kind = kinds[use.variantId] else { continue }
            for set in use.sets where set.isComparable(as: kind) {
                if let current = best[use.variantId], !set.isBetter(than: current.set, as: kind) {
                    continue
                }
                best[use.variantId] = (index, set)
            }
        }
        let workoutCounts = uses.reduce(into: [UUID: Int]()) { $0[$1.variantId, default: 0] += 1 }

        return uses.enumerated().map { index, use in
            let mark = best[use.variantId]
            let isMarked = mark?.index == index && workoutCounts[use.variantId, default: 0] > 1
            return ExerciseHistoryEntry(
                session: use.session,
                variantId: use.variantId,
                sets: use.sets,
                bestSet: isMarked ? mark?.set : nil
            )
        }
    }
}

extension WorkoutSet {
    fileprivate func isComparable(as kind: WeightKind) -> Bool {
        (reps ?? 0) > 0 && (kind == .bodyweight || weight != nil)
    }

    /// More load, or more repetitions with the same load. Less assistance is more load.
    fileprivate func isBetter(than other: WorkoutSet, as kind: WeightKind) -> Bool {
        let gain: Double
        switch kind {
        case .absolute, .added: gain = (weight ?? 0) - (other.weight ?? 0)
        case .assisted: gain = (other.weight ?? 0) - (weight ?? 0)
        case .bodyweight: gain = 0
        }
        return abs(gain) <= WeightMath.epsilon ? (reps ?? 0) > (other.reps ?? 0) : gain > 0
    }
}
