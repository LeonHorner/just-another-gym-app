import Foundation

/// Decides how long to rest after a set of an exercise. Rests are whole seconds; 0 means no rest.
public enum RestDuration {
    /// Used when neither the workout, the plan nor the exercise sets a rest.
    public static let appDefaultSeconds = 90

    /// The most specific rest that is set: running workout, plan entry, exercise, app.
    public static func resolve(
        sessionOverride: Int? = nil,
        planOverride: Int? = nil,
        exerciseDefault: Int?
    ) -> Int {
        sessionOverride ?? planOverride ?? exerciseDefault ?? appDefaultSeconds
    }
}

extension Sequence where Element == Exercise {
    /// The rest an exercise has without an override. The app default for an unknown exercise.
    public func defaultRestSeconds(of exerciseId: UUID) -> Int {
        RestDuration.resolve(exerciseDefault: first { $0.id == exerciseId }?.defaultRestSeconds)
    }

    /// The rest of a plan entry: its own one, or the current default of its exercise.
    public func restSeconds(of entry: PlanExercise) -> Int {
        RestDuration.resolve(
            planOverride: entry.restSeconds,
            exerciseDefault: defaultRestSeconds(of: entry.exerciseId)
        )
    }
}
