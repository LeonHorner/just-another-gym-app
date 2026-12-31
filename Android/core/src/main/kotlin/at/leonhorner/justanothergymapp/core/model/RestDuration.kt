package at.leonhorner.justanothergymapp.core.model

import java.util.UUID

/**
 * Decides how long to rest after a set of an exercise. Rests are whole seconds; 0 means no rest.
 */
object RestDuration {
    /** Used when neither the workout, the plan nor the exercise sets a rest. */
    const val APP_DEFAULT_SECONDS = 90

    /** The most specific rest that is set: running workout, plan entry, exercise, app. */
    fun resolve(
        sessionOverride: Int? = null,
        planOverride: Int? = null,
        exerciseDefault: Int?,
    ): Int = sessionOverride ?: planOverride ?: exerciseDefault ?: APP_DEFAULT_SECONDS
}

/** The rest an exercise has without an override. The app default for an unknown exercise. */
fun List<Exercise>.defaultRestSecondsOf(exerciseId: UUID): Int =
    RestDuration.resolve(exerciseDefault = firstOrNull { it.id == exerciseId }?.defaultRestSeconds)

/** The rest of a plan entry: its own one, or the current default of its exercise. */
fun List<Exercise>.restSecondsOf(entry: PlanExercise): Int =
    RestDuration.resolve(
        planOverride = entry.restSeconds,
        exerciseDefault = defaultRestSecondsOf(entry.exerciseId),
    )
