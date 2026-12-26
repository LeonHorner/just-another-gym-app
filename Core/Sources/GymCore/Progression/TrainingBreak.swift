import Foundation

/// Time since an exercise and its primary muscles were last trained, in whole days.
public struct TrainingBreak: Sendable, Equatable {
    public var exerciseDays: Int
    /// Never more than `exerciseDays`, because the exercise trains its muscles itself.
    public var muscleDays: Int

    public init(exerciseDays: Int, muscleDays: Int) {
        self.exerciseDays = exerciseDays
        self.muscleDays = muscleDays
    }

    public var exerciseWeeks: Int { exerciseDays / 7 }

    /// Strength fades slowly, so shortly after the last session nothing changes.
    public var pausesProgress: Bool { exerciseDays > 14 }

    /// Share of the weight to take off, or `nil` while the muscles are still trained enough.
    public var weightReduction: Double? {
        if muscleDays > 42 { return 0.2 }
        if muscleDays > 21 { return 0.1 }
        return nil
    }
}

extension [WorkoutSession] {
    /// Break of `exerciseId` until `now`, in any variant and on any day. `nil` if it was never done. Days are rounded,
    /// so the time of day does not matter. Without primary muscles only the exercise itself counts.
    public func trainingBreak(
        ofExercise exerciseId: UUID,
        exercises: [Exercise],
        variants: [Variant],
        now: Date
    ) -> TrainingBreak? {
        let muscles = Set(exercises.first { $0.id == exerciseId }.map(muscleKeys) ?? [])
        let sameMuscle = exercises.filter { !muscles.isDisjoint(with: muscleKeys($0)) }.map(\.id)
        guard let exerciseDays = days(since: [exerciseId], variants: variants, now: now) else {
            return nil
        }
        let muscleExerciseIds = Set(sameMuscle).union([exerciseId])
        let muscleDays = days(since: muscleExerciseIds, variants: variants, now: now)
        return TrainingBreak(exerciseDays: exerciseDays, muscleDays: muscleDays ?? exerciseDays)
    }

    private func muscleKeys(_ exercise: Exercise) -> [String] {
        exercise.primaryMuscles.map { $0.lowercased() }
    }

    private func days(since exerciseIds: Set<UUID>, variants: [Variant], now: Date) -> Int? {
        let variantIds = Set(variants.filter { exerciseIds.contains($0.exerciseId) }.map(\.id))
        let uses = filter { session in
            session.exercises.contains { exercise in
                variantIds.contains(exercise.variantId)
                    && exercise.sets.contains { $0.type == .working }
            }
        }
        guard let last = uses.map(\.startedAt).max() else { return nil }
        let hours = Int(Swift.max(0, now.timeIntervalSince(last)) / 3600)
        return (hours + 12) / 24
    }
}
