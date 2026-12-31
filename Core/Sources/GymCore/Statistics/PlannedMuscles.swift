import Foundation

/// A muscle group with the working sets that a training day or plan provides for it.
public struct PlannedMuscle: Sendable, Equatable, Identifiable {
    public var id: String { muscle }
    public var muscle: String
    /// Primary counts `1.0`, secondary counts `0.5`, as in `StatisticsEngine.muscleVolume`.
    public var workingSets: Double
    /// Whether at least one exercise trains the group as a primary muscle.
    public var isPrimary: Bool

    public init(muscle: String, workingSets: Double, isPrimary: Bool) {
        self.muscle = muscle
        self.workingSets = workingSets
        self.isPrimary = isPrimary
    }
}

extension TrainingDay {
    /// The muscle groups of this day, most working sets first.
    public func plannedMuscles(exercises library: [Exercise]) -> [PlannedMuscle] {
        GymCore.plannedMuscles(of: self.exercises, library: library)
    }
}

extension [TrainingDay] {
    /// The muscle groups of all days of a plan together, each day trained once. Most working sets first.
    public func plannedMuscles(exercises library: [Exercise]) -> [PlannedMuscle] {
        GymCore.plannedMuscles(of: flatMap(\.exercises), library: library)
    }
}

private func plannedMuscles(of planned: [PlanExercise], library: [Exercise]) -> [PlannedMuscle] {
    // Stored data can repeat an id after an import by an earlier version. The first entry counts.
    let exerciseByID = Dictionary(
        library.map { ($0.id, $0) },
        uniquingKeysWith: { first, _ in first }
    )
    var totals: [String: PlannedMuscle] = [:]

    func add(_ sets: Double, to muscle: String, isPrimary: Bool) {
        var total =
            totals[muscle] ?? PlannedMuscle(muscle: muscle, workingSets: 0, isPrimary: false)
        total.workingSets += sets
        total.isPrimary = total.isPrimary || isPrimary
        totals[muscle] = total
    }

    for entry in planned where entry.sets > 0 {
        guard let exercise = exerciseByID[entry.exerciseId] else { continue }
        // An imported exercise can list a muscle twice or as both.
        let primary = Set(exercise.primaryMuscles)
        for muscle in primary {
            add(Double(entry.sets), to: muscle, isPrimary: true)
        }
        for muscle in Set(exercise.secondaryMuscles).subtracting(primary) {
            add(Double(entry.sets) * 0.5, to: muscle, isPrimary: false)
        }
    }
    // Halves add up exactly, so the sums can be compared directly.
    return totals.values.sorted {
        $0.workingSets != $1.workingSets
            ? $0.workingSets > $1.workingSets : $0.muscle < $1.muscle
    }
}
