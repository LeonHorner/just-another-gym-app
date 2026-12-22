package at.leonhorner.justanothergymapp.training

import at.leonhorner.justanothergymapp.core.model.WorkoutSession

/**
 * A logged workout that is read-only until editing starts explicitly.
 * Changes are collected in a draft, so cancelling restores the saved state.
 */
class SessionEditing private constructor(
    private val saved: WorkoutSession,
    /** The workout to show. */
    val session: WorkoutSession,
    val isEditing: Boolean,
) {
    constructor(session: WorkoutSession) : this(saved = session, session = session, isEditing = false)

    val hasChanges: Boolean
        get() = session != saved

    fun begin(): SessionEditing = SessionEditing(saved, session, isEditing = true)

    fun cancel(): SessionEditing = SessionEditing(saved)

    /** Ends editing and makes the current state the saved one. */
    fun commit(): SessionEditing = SessionEditing(session)

    /** Changes are ignored while the workout is only being viewed. */
    fun update(transform: (WorkoutSession) -> WorkoutSession): SessionEditing =
        if (isEditing) SessionEditing(saved, transform(session), isEditing = true) else this
}
