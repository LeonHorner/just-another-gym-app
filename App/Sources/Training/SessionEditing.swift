import Foundation
import GymCore

/// A logged workout that is read-only until editing starts explicitly.
/// Changes are collected in a draft, so cancelling restores the saved state.
struct SessionEditing: Equatable {
    private(set) var saved: WorkoutSession
    private(set) var isEditing = false
    private var draft: WorkoutSession

    /// The session to show. Writes are ignored while the workout is only being viewed.
    var session: WorkoutSession {
        get { draft }
        set {
            guard isEditing else { return }
            draft = newValue
        }
    }

    var hasChanges: Bool { isEditing && draft != saved }

    init(session: WorkoutSession) {
        saved = session
        draft = session
    }

    mutating func begin() {
        isEditing = true
    }

    mutating func cancel() {
        draft = saved
        isEditing = false
    }

    /// Starts the added exercise with one set that has the values of the last time.
    mutating func addExercise(variantId: UUID, history: [WorkoutSession]) {
        let last = history.sorted { $0.startedAt > $1.startedAt }.lazy
            .flatMap(\.exercises)
            .filter { $0.variantId == variantId }
            .flatMap(\.sets)
            .first { $0.type == .working }
        let set = WorkoutSet(type: .working, weight: last?.weight, reps: last?.reps)
        session.exercises.append(SessionExercise(variantId: variantId, sets: [set]))
    }

    /// Number of a working set. Warm-up sets are not counted.
    static func workingSetNumber(at index: Int, in sets: [WorkoutSet]) -> Int {
        sets.prefix(index + 1).filter { $0.type == .working }.count
    }

    /// Returns the changed session, or nil when there is nothing to save.
    /// Sets and exercises without any value are left out.
    mutating func commit() -> WorkoutSession? {
        let changed = hasChanges
        if changed {
            for index in draft.exercises.indices {
                draft.exercises[index].sets.removeAll {
                    $0.weight == nil && $0.reps == nil && $0.distanceMeters == nil
                        && $0.durationSeconds == nil
                }
            }
            draft.exercises.removeAll { $0.sets.isEmpty && ($0.note ?? "").isEmpty }
        }
        saved = draft
        isEditing = false
        return changed ? saved : nil
    }
}
