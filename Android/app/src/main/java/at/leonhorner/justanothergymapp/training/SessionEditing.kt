package at.leonhorner.justanothergymapp.training

import at.leonhorner.justanothergymapp.core.model.SessionExercise
import at.leonhorner.justanothergymapp.core.model.SetType
import at.leonhorner.justanothergymapp.core.model.WorkoutSession
import at.leonhorner.justanothergymapp.core.model.WorkoutSet
import java.util.UUID

/**
 * A logged workout that is read-only until editing starts explicitly. Changes are collected in a
 * draft, so cancelling restores the saved state.
 */
class SessionEditing
private constructor(
    private val saved: WorkoutSession,
    /** The workout to show. */
    val session: WorkoutSession,
    val isEditing: Boolean,
) {
    constructor(
        session: WorkoutSession
    ) : this(saved = session, session = session, isEditing = false)

    val hasChanges: Boolean
        get() = session != saved

    fun begin(): SessionEditing = SessionEditing(saved, session, isEditing = true)

    fun cancel(): SessionEditing = SessionEditing(saved)

    /**
     * Ends editing and makes the current state the saved one. Sets and exercises without any value
     * are left out.
     */
    fun commit(): SessionEditing {
        if (!hasChanges) return SessionEditing(saved)
        val exercises =
            session.exercises
                .map { entry -> entry.copy(sets = entry.sets.filterNot { it.isEmpty }) }
                .filter { it.sets.isNotEmpty() || !it.note.isNullOrBlank() }
        return SessionEditing(session.copy(exercises = exercises))
    }

    /** Starts the added exercise with one set that has the values of the last time. */
    fun addExercise(variantId: UUID, history: List<WorkoutSession>): SessionEditing =
        update { current ->
            val last =
                history
                    .sortedByDescending { it.startedAt }
                    .firstNotNullOfOrNull { past ->
                        past.exercises
                            .filter { it.variantId == variantId }
                            .flatMap { it.sets }
                            .firstOrNull { it.type == SetType.working }
                    }
            val set = WorkoutSet(SetType.working, weight = last?.weight, reps = last?.reps)
            current.copy(
                exercises =
                    current.exercises + SessionExercise(variantId = variantId, sets = listOf(set))
            )
        }

    private val WorkoutSet.isEmpty: Boolean
        get() = weight == null && reps == null && distanceMeters == null && durationSeconds == null

    /** Changes are ignored while the workout is only being viewed. */
    fun update(transform: (WorkoutSession) -> WorkoutSession): SessionEditing =
        if (isEditing) SessionEditing(saved, transform(session), isEditing = true) else this
}
