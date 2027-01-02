package at.leonhorner.justanothergymapp.data

import at.leonhorner.justanothergymapp.core.model.PlannedWorkout
import at.leonhorner.justanothergymapp.core.model.gatheringSupersets
import java.time.LocalDate
import java.util.UUID

/** Input of the editor for a planned single workout. Nothing is stored until it is saved. */
data class PlannedWorkoutDraft(
    private val workout: PlannedWorkout,
    val name: String = workout.name,
    val day: LocalDate? = workout.day,
    val gymId: UUID? = workout.gymId,
    val note: String = workout.note.orEmpty(),
    /**
     * Holds the exercises in its only day, so that they are edited exactly like those of a plan.
     */
    val plan: PlanDraft =
        PlanDraft(
            days =
                listOf(
                    PlanDraft.Day(
                        id = workout.id,
                        name = "",
                        exercises =
                            workout.exercises.gatheringSupersets().map(PlanDraft.Exercise::of),
                    )
                )
        ),
) {
    val isValid: Boolean
        get() = name.isNotBlank() && plan.days.single().exercises.all { it.repRange != null }

    fun toWorkout(): PlannedWorkout =
        workout.copy(
            name = name.trim(),
            day = day,
            gymId = gymId,
            note = note.trim().ifEmpty { null },
            exercises = plan.days.single().exercises.map { it.toPlanExercise() },
        )

    companion object {
        /**
         * Days to choose from: from [today] two years ahead, and [chosen] even if it has passed.
         */
        fun selectableDays(today: LocalDate, chosen: LocalDate?): ClosedRange<LocalDate> =
            minOf(today, chosen ?: today)..maxOf(today.plusYears(2), chosen ?: today)
    }
}
