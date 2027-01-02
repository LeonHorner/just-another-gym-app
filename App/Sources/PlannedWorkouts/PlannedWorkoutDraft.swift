import Foundation
import GymCore

/// Input of the editor for a planned single workout. Nothing is stored until it is saved.
struct PlannedWorkoutDraft: Equatable {
    private let workout: PlannedWorkout
    var name: String
    var day: CalendarDay?
    var gymId: UUID?
    var note: String
    /// Holds the exercises in its only day, so that they are edited exactly like those of a plan.
    var plan: PlanDraft

    init(_ workout: PlannedWorkout) {
        self.workout = workout
        name = workout.name
        day = workout.day
        gymId = workout.gymId
        note = workout.note ?? ""
        plan = PlanDraft(exercises: workout.exercises)
    }

    var isValid: Bool { !name.trimmed.isEmpty }

    func hasChanges(from original: PlannedWorkoutDraft) -> Bool {
        name != original.name || day != original.day || gymId != original.gymId
            || note != original.note || plan.days != original.plan.days
    }

    var result: PlannedWorkout {
        var result = workout
        result.name = name.trimmed
        result.day = day
        result.gymId = gymId
        result.note = note.trimmed.isEmpty ? nil : note.trimmed
        result.exercises = plan.days[0].exercises.map { exercise in
            var exercise = exercise
            exercise.note = exercise.note.flatMap { $0.trimmed.isEmpty ? nil : $0.trimmed }
            return exercise
        }
        return result
    }

    /// Days to choose from: from today two years ahead, and the chosen one even if it has passed.
    static func selectableDays(today: Date, chosen: CalendarDay?, calendar: Calendar)
        -> ClosedRange<Date>
    {
        let first = calendar.startOfDay(for: today)
        let last = calendar.date(byAdding: .year, value: 2, to: first) ?? first
        guard let chosen = chosen?.start(in: calendar) else { return first...last }
        return min(first, chosen)...max(last, chosen)
    }
}

extension String {
    fileprivate var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
