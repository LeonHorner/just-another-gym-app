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

    /// Returns the changed session, or nil when there is nothing to save.
    mutating func commit() -> WorkoutSession? {
        let changed = hasChanges
        saved = draft
        isEditing = false
        return changed ? saved : nil
    }
}
